#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Forward Tests` {
        static let source = """
            public enum VaultContracts {}

            extension VaultContracts {
                public struct API: API.Interface, Sendable {
                    public protocol Interface {}
                }
            }

            extension VaultContracts.API: HTTP.Interface {}

            extension VaultContracts.API {
                public struct Query: Sendable {
                    public init(filter: String?, size: Int32?) {}
                }
            }

            public enum Vault {}

            extension Vault {
                public typealias API = VaultContracts.API

                public struct Failure: Error {}

                public struct Reply: Sendable {}

                public struct Path: Sendable {
                    package let contract: VaultContracts.API

                    public init(_ api: VaultContracts.API) { contract = api }
                }
            }

            extension Vault.Path {
                public struct Project: Sendable {
                    package let contract: VaultContracts.API
                    package let projectId: String
                }
            }

            extension Vault.Path {
                public func project(_ projectId: String) -> Vault.Path.Project { .init(contract: contract, projectId: projectId) }
            }

            extension Vault.Path.Project {
                public struct Secrets: Sendable {
                    package let contract: VaultContracts.API
                    package let projectId: String
                }
            }

            extension Vault.Path.Project {
                public var secrets: Vault.Path.Project.Secrets { .init(contract: contract, projectId: projectId) }
            }

            extension Vault.Path.Project.Secrets {
                public func list(filter: String? = nil, size: Int32? = nil) async throws(Vault.Failure) -> Vault.Reply {
                    try await self.contract.projects.secrets.list(
                        projectId: self.projectId,
                        VaultContracts.API.Query(filter: filter, size: size)
                    ).body
                }

                public func delete(_ name: String, force: Bool = false) async throws(Vault.Failure) {
                    _ = try await self.contract.projects.secrets.delete(projectId: self.projectId, name: name, force: force)
                }

                public func twice(_ name: String) async throws(Vault.Failure) {
                    try await self.contract.projects.secrets.delete(projectId: self.projectId, name: name)
                    try await self.contract.projects.secrets.delete(projectId: self.projectId, name: name)
                }
            }
            """

        static func plan(_ source: String) -> Fleet.Counted.Plan {
            Fleet.Counted.plan(Fleet.Counted.declarations(in: source), types: Fleet.Counted.types(in: source))
        }

        static func inlined(_ expression: String, in plan: Fleet.Counted.Plan) -> String {
            plan.values.reversed().reduce(expression) { $0.replacing("Self.\($1.name)", with: $1.expression) }
        }

        @Test
        func `a chain of calls starts at an interface that answers each request`() throws {
            let plan = Self.plan(Self.source)
            let api = try #require(plan.values.first { $0.type == "VaultContracts.API" }, "\(plan.refusals)")
            #expect(api.expression.hasPrefix("VaultContracts.API(sending: {"))
            #expect(plan.imports.contains("HTTP_Router"))
            let steps = plan.calls.filter { ["Vault.Path.project(_:)", "Vault.Path.Project.secrets"].contains($0.declaration) }
            #expect(steps.map(\.expected) == [0, 0])
            #expect(steps.allSatisfy { $0.forwarded == nil })
        }

        @Test
        func `a chain method is held to the call it forwards to`() throws {
            let plan = Self.plan(Self.source)
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0) })
            let api = try #require(plan.values.first { $0.type == "VaultContracts.API" }).name
            let list = try #require(calls["Vault.Path.Project.Secrets.list(filter:size:)"])
            let sent = try #require(list.forwarded)
            #expect(
                Self.inlined(sent.replacing("Self.\(api)", with: "api"), in: plan)
                    == "try? await api.projects.secrets.list( projectId: \"a\", VaultContracts.API.Query(filter: nil, size: nil) ).body"
            )
            let delete = try #require(calls["Vault.Path.Project.Secrets.delete(_:force:)"]?.forwarded)
            #expect(
                Self.inlined(delete.replacing("Self.\(api)", with: "api"), in: plan)
                    == "try? await api.projects.secrets.delete(projectId: \"a\", name: \"a\", force: false)"
            )
            #expect(list.uses.contains(api))
        }

        @Test
        func `a method that does more than forward keeps the number its result gives`() throws {
            let plan = Self.plan(Self.source)
            let twice = try #require(plan.calls.first { $0.declaration == "Vault.Path.Project.Secrets.twice(_:)" })
            #expect(twice.forwarded == nil)
            #expect(twice.expected == 0)
        }

        @Test
        func `a method that forwards to a value that is no interface keeps the number its result gives`() throws {
            let plan = Self.plan(
                """
                public struct Engine: Sendable {
                    public init() {}
                    public func run(_ speed: Int) async -> Int { speed }
                }
                public struct Car: Sendable {
                    package let engine: Engine
                    public init(engine: Engine) { self.engine = engine }
                    public func drive(speed: Int) async -> Int { await self.engine.run(speed) }
                }
                """
            )
            let drive = try #require(plan.calls.first { $0.declaration == "Car.drive(speed:)" })
            #expect(drive.forwarded == nil)
        }

        @Test
        func `the suite counts the forwarded call and holds the method to it`() throws {
            let plan = Self.plan(Self.source)
            let suite = Fleet.Counted.Suite(module: "Vault", imports: ["Vault"], plan: plan)
            let list = try #require(plan.calls.first { $0.declaration == "Vault.Path.Project.Secrets.list(filter:size:)" })
            let sent = try #require(list.forwarded)
            #expect(suite.text.contains("Self.awaited(call, forwarded, isDeep: true)"))
            #expect(suite.text.contains("Self.awaited(call, body, isDeep: true)"))
            #expect(list.test == "Vault.Path.Project.Secrets.list(filter:size:) makes no more allocations than the call it forwards to")
            #expect(
                suite.text.contains(
                    "Self.record(\"\(list.test)\", within: { Benchmark.consume(\(sent)) }) { Benchmark.consume(\(list.expression)) }"
                )
            )
        }

        static func forward(_ method: Swift.String) -> Fleet.Counted.Forward? {
            Fleet.Counted.declarations(in: "extension Car { public \(method) }").first?.forward
        }

        @Test
        func `a method that forwards is read as the text, stored values and parameters of its call`() {
            let drive = Self.forward("func drive(at speed: Int = 1, _ `in`: Int) async -> Int { await self.`engine`.run(speed, self.gear, in: `in`) }")
            #expect(drive?.receiver == "engine")
            #expect(
                drive?.parts == [
                    .stored("engine"), .text(".run("), .parameter(0, fallback: "1"), .text(", "), .stored("gear"), .text(", in: "),
                    .parameter(1, fallback: nil), .text(")"),
                ]
            )
            let implicit = Self.forward("func drive() async -> Int {\n self.engine.run(Speed.fast)\n}")
            #expect(implicit?.parts == [.stored("engine"), .text(".run(Speed.fast)")])
            #expect(Self.forward("func drive() async throws { return try await self.engine.run() }")?.receiver == "engine")
            #expect(Self.forward("func drive(_: Int, _: Int) async { _ = await self.engine.run() }")?.receiver == "engine")
        }

        @Test(
            arguments: [
                "func drive() async { }", "func drive() async { await self.engine.run(); stop() }", "func drive() async { await self.engine.run(speed) }",
                "func drive() async { await self.engine.run { 1 } }", "func drive() async -> Int { await self.engine.speed }",
                "func drive() async { await engine.run() }", "func drive() async { try? await self.engine.run() }",
                "func drive() async { speed = await self.engine.run() }", "func drive() { self.engine.run() }", "var speed: Int { get async { await self.engine.run() } }",
                "func drive() async { await self.engine.run(Self.speed) }",
            ]
        )
        func `a method that does anything else forwards nothing`(method: Swift.String) {
            let forward = Self.forward(method)
            #expect(forward == nil, "\(Swift.String(describing: forward))")
        }
    }
#endif
