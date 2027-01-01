#if Command
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Testing

    @Suite
    struct `Fleet.Counted+names Tests` {
        static func plan(_ source: Swift.String) -> Source::Source.Swift.Plan {
            Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), types: Source::Source.Swift.types(in: source), vocabulary: .fleet)
        }

        @Test
        func `a type a where clause names in its own scope is written so that it is found outside that scope`() {
            let source = """
                public enum Mail {}
                extension Mail {
                    public struct Reader {
                        public init() {}
                    }
                }
                extension Mail.Reader {
                    public enum Event: Sendable { case end }
                    public struct Parts<Base: AsyncSequence> where Base.Element == Event {
                        public init(_ base: Base) {}
                        public func first() -> Int { 0 }
                    }
                }
                """
            let plan = Self.plan(source)
            let types = plan.values.map(\.type)
            #expect(plan.calls.contains { $0.declaration == "Mail.Reader.Parts.first()" }, "\(plan.refusals.map(\.reason))")
            #expect(types.contains { $0.contains("Counted_Sequence<Mail.Reader.Event, ") }, "\(types)")
            #expect(!types.contains { $0.contains("<Event") }, "\(types)")
            let suite = Benchmark.Suite(module: "Mail_Kit", imports: [], plan: plan)
            #expect(suite.text.contains("private struct Counted_Sequence<"))
        }
    }
#endif
