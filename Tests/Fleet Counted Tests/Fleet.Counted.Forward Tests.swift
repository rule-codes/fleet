#if Command
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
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

        static let graph = """
            public enum GraphQL {}
            extension GraphQL {
                public struct Fields<Object> { public init() {} }
                public struct Choice<Object, Value> { public init() {} }
                public struct Reply<Value> {}
            }

            public enum Shop {}
            extension Shop {
                public enum Query {}
                public enum Item {}
                public struct Failure: Error {}
                public struct API: API.Interface, Sendable { public protocol Interface {} }
                public struct Path: Sendable {
                    package let contract: Shop.API
                    public init(_ api: Shop.API) { contract = api }
                }
            }
            extension Shop.API: HTTP.Interface {}

            extension GraphQL.Fields<Shop.Item> {
                public func label(language: String) -> GraphQL.Choice<Shop.Item, String> {
                    .init("label", [.init("language", language)])
                }
                public func related<Value>(
                    after cursor: String? = nil,
                    _ choose: (GraphQL.Fields<Shop.Item>) -> GraphQL.Choice<Shop.Item, Value>
                ) -> GraphQL.Choice<Shop.Item, Value> {
                    .init("related", [.init("after", cursor)], choosing: choose(.init())) { $0 }
                }
                public func on<Value>(
                    _: Shop.Item.Type,
                    _ choose: (GraphQL.Fields<Shop.Item>) -> GraphQL.Choice<Shop.Item, Value>
                ) -> GraphQL.Choice<Shop.Item, Value?> {
                    .init(on: "Item", choose(.init()))
                }
            }

            extension GraphQL.Fields<Shop.Query> {
                public func item<Value>(
                    _ choose: (GraphQL.Fields<Shop.Item>) -> GraphQL.Choice<Shop.Item, Value>
                ) -> GraphQL.Choice<Shop.Query, Value?> {
                    .init("item", choosing: choose(.init())) { $0.optional }
                }
            }

            extension Shop.Path {
                public struct Query: Sendable { package let contract: Shop.API }
                public var query: Shop.Path.Query { .init(contract: contract) }
            }

            extension Shop.Path.Query {
                public func item<Value>(
                    _ choose: (GraphQL.Fields<Shop.Item>) -> GraphQL.Choice<Shop.Item, Value>
                ) async throws(Shop.Failure) -> GraphQL.Reply<Value?> {
                    try await self.asked(GraphQL.Fields<Shop.Query>().item(choose), named: "item")
                }

                private func asked<Value>(_ choice: GraphQL.Choice<Shop.Query, Value>, named name: String) async throws(Shop.Failure) -> GraphQL.Reply<Value> {
                    try await choice.send(named: name) { (request: GraphQL.Request) async throws(Shop.Failure) in
                        try await self.contract.create(request.query)
                    }
                }
            }
            """

        static func plan(_ source: String) -> Source::Source.Swift.Plan {
            Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), types: Source::Source.Swift.types(in: source), vocabulary: .fleet)
        }

        @Test
        func `the suite counts the forwarded call and holds the method to it`() throws {
            let plan = Self.plan(Self.source)
            let suite = Benchmark.Suite(module: "Vault", imports: ["Vault"], plan: plan)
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

        @Test
        func `the suite allows one more allocation where a generic method takes a function`() throws {
            let plan = Self.plan(Self.graph)
            let text = Benchmark.Suite(module: "Shop", imports: [], plan: plan).text
            let on = try #require(plan.calls.first { $0.declaration == "GraphQL.Fields<Shop.Item>.on(_:_:)" })
            #expect(on.test == "GraphQL.Fields<Shop.Item>.on(_:_:) makes no more allocations than the call it forwards to and one more")
            #expect(text.contains("Self.record(\"\(on.test)\", within: { Benchmark.consume(\(try #require(on.forwarded))) }, allowing: 1) {"))
        }
    }
#endif
