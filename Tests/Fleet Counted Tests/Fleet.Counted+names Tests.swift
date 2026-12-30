#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted+names Tests` {
        static func plan(_ source: Swift.String) -> Fleet.Counted.Plan {
            Fleet.Counted.plan(Fleet.Counted.declarations(in: source), types: Fleet.Counted.types(in: source))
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
            let suite = Fleet.Counted.Suite(module: "Mail_Kit", imports: [], plan: plan)
            #expect(suite.text.contains("private struct Counted_Sequence<"))
        }

        @Test
        func `the module of a type that only an argument of a value's type names is imported`() {
            let source = """
                public enum Mail {
                    public static func client(over client: Client) -> Int { 0 }
                }
                """
            var types = Fleet.Counted.types(in: source)
            types.merge(.known(in: "public struct Octet { public init() {} }", module: "Octets", traits: []))
            types.merge(
                .known(
                    in: """
                        public struct Reply<Content> { public init(status: Int) {} }
                        public struct Client {
                            public init(send: @escaping (Int) -> Reply<[Octet]>) {}
                        }
                        """,
                    module: "Clients",
                    traits: []
                )
            )
            let plan = Fleet.Counted.plan(Fleet.Counted.declarations(in: source), types: types)
            #expect(plan.calls.contains { $0.declaration == "Mail.client(over:)" }, "\(plan.refusals.map(\.reason))")
            #expect(plan.imports.contains("Octets"), "\(plan.imports) \(plan.values.map(\.type))")
            #expect(plan.imports.contains("Clients"))
        }

        @Test
        func `a type a where clause states is not looked up again in the scope of the declaration`() {
            let source = """
                public struct Storage<Element> {
                    public struct Contiguous<Bound> {
                        public init() {}
                    }
                }
                public enum Buffer {
                    public struct Storage<Base> {}
                    public struct Linear<S> {
                        public init(_ storage: S) {}
                    }
                }
                extension Buffer.Linear where S == Storage<UInt8>.Contiguous<Int> {
                    public func filled(_ other: S) -> Int { 0 }
                }
                """
            let plan = Self.plan(source)
            let written = plan.values.flatMap { [$0.type, $0.expression] } + plan.calls.flatMap { $0.setup + [$0.expression] }
            #expect(plan.calls.contains { $0.declaration == "Buffer.Linear.filled(_:)" }, "\(plan.refusals.map(\.reason))")
            #expect(!written.contains { $0.contains("Buffer.Storage<") }, "\(written)")
        }

        @Test
        func `a declaration alone under its name may be recorded with its types too`() {
            let declarations = Fleet.Counted.declarations(in: "extension Kit { public func pick(_ index: Int) -> Int { 0 } }")
            let recorded: Swift.Set<Swift.String> = ["Kit.pick(_: Int)", "Kit.pick(_:)", "Kit.pick(_: UInt)"]
            #expect(
                Fleet.Counted.entries(recorded: recorded, in: declarations)
                    == ["Kit.pick(_: Int)": "Kit.pick(_:)", "Kit.pick(_:)": "Kit.pick(_:)", "Kit.pick(_: UInt)": "Kit.pick(_: UInt)"]
            )
        }

        @Test
        func `a declaration with a clause may be recorded without it when it stands alone`() {
            let declarations = Fleet.Counted.declarations(in: "extension Kit { public func pick<T>(_ index: T) where T: Hashable {} }")
            #expect(
                Fleet.Counted.entries(recorded: ["Kit.pick(_: T)", "Kit.pick(_: T) where T: Hashable"], in: declarations)
                    == ["Kit.pick(_: T)": "Kit.pick(_:)", "Kit.pick(_: T) where T: Hashable": "Kit.pick(_:)"]
            )
        }
    }
#endif
