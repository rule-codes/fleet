#if Command
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Testing

    @Suite
    struct `Fleet.Counted+values Tests` {
        static func plan(_ source: Swift.String, knowing more: Source::Source.Swift.Types = .init()) -> Source::Source.Swift.Plan {
            var types = Source::Source.Swift.types(in: source)
            types.merge(more)
            return Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), types: types, vocabulary: .fleet)
        }

        static func expression(_ plan: Source::Source.Swift.Plan, _ declaration: Swift.String) -> Swift.String? {
            plan.calls.first { $0.declaration == declaration }?.expression
        }

        @Test
        func `an async declaration is called with await, as a hand-written call counts it`() {
            let source = """
                public struct Box: Sendable {
                    public init() {}
                    public func load() async -> Int { 0 }
                    public func fetch() async throws -> Int { 0 }
                    public var ready: Bool { get async { true } }
                    public static func make() async -> Int { 0 }
                }
                """
            let plan = Self.plan(source)
            #expect(plan.refusals.isEmpty)
            #expect(Self.expression(plan, "Box.load()")?.hasPrefix("await Self.") == true)
            #expect(Self.expression(plan, "Box.fetch()")?.hasPrefix("try? await Self.") == true)
            #expect(Self.expression(plan, "Box.ready")?.hasPrefix("await Self.") == true)
            #expect(Self.expression(plan, "Box.make()") == "await Box.make()")
            let suite = Benchmark.Suite(module: "Kit", imports: [], plan: plan)
            #expect(suite.text.contains("{ Benchmark.consume(await Box.make()) }"))
        }

        @Test
        func `a type of another module is made from that module's declarations, and the module is imported`() {
            let source = """
                public struct Box: Sendable {
                    public func fill(_ shelf: Shelf) -> Int { 0 }
                }
                extension Box {
                    public init() {}
                }
                """
            let other = Source::Source.Swift.Types.known(
                in: """
                    public struct Shelf: Sendable {
                        public init(depth: Int) {}
                    }
                    """,
                module: "Kit_Shelf"
            )
            #expect(Self.plan(source).refusals.map(\.declaration) == ["Box.fill(_:)"])
            let plan = Self.plan(source, knowing: other)
            #expect(plan.refusals.isEmpty)
            #expect(plan.values.contains { $0.type == "Shelf" && $0.expression.hasPrefix("Shelf(depth: Self.") })
            #expect(plan.imports == ["Kit_Shelf"])
            #expect(!plan.calls.contains { $0.declaration.hasPrefix("Shelf") })
            let suite = Benchmark.Suite(module: "Kit", imports: [], guarded: plan.imports, plan: plan)
            #expect(suite.text.contains("#if canImport(Kit_Shelf)"))
        }
    }
#endif
