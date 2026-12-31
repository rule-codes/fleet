#if Command
    import Fleet
    import Compiler
    import Compiler_Symbol_Graph
    import Compiler_Symbol_Index
    import Text
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.Laws Tests` {
        static func interface(_ name: Swift.String, _ identifier: Swift.String) -> Compiler.Symbol.Index.Symbol { .init(kind: .interface, name: name, identifier: identifier) }

        @Test func `a suite of a protocol runs the laws of every protocol it refines, in a circle too`() {
            let laws = Fleet.Required.Laws(
                demangled: ["s:law": "Kit.law<A where A: Kit.C>(A) -> Swift.Bool", "s:other": "Kit.f() -> Swift.Bool", "s:unknown": "Kit.law<A where A: Kit.D>(A) -> Swift.Bool"],
                names: ["s:C": "Kit.C"],
                refinements: ["s:C": ["s:B"], "s:B": ["s:A", "s:C"]],
                requirements: ["s:C": ["f()"]]
            )
            #expect(laws.suites == ["s:law": ["s:A", "s:B", "s:C"], "s:unknown": []])
            #expect(laws.requirements == ["s:C": ["f()"]])
            #expect(laws.refinements == ["s:C": ["s:B"], "s:B": ["s:A", "s:C"]])
        }

        @Test func `the requirements of a protocol are its members, those of another type are none`() {
            let found = Fleet.Required.Laws.requirements(in: [
                .init(symbol: .init(kind: .function, name: "`f`()", identifier: "s:f"), roles: .definition, line: 1, relations: [.init(roles: .child, symbol: Self.interface("P", "s:P"))]),
                .init(
                    symbol: .init(kind: .function, name: "g()", identifier: "s:g"),
                    roles: .definition,
                    line: 1,
                    relations: [.init(roles: .child, symbol: .init(kind: .other, name: "A", identifier: "s:A"))]
                ),
                .init(symbol: .init(kind: .function, name: "h()", identifier: "s:h"), roles: .definition, line: 1, relations: [.init(roles: .override, symbol: Self.interface("P", "s:P"))]),
            ])
            #expect(found == ["s:P": ["f()"]])
        }

        @Test func `a protocol refines the protocols it is based on, and is known without any`() {
            let found = Fleet.Required.Laws.refinements(in: [
                .init(
                    symbol: Self.interface("P", "s:P"),
                    roles: .reference,
                    line: 1,
                    relations: [
                        .init(roles: .base, symbol: Self.interface("Q", "s:Q")), .init(roles: .child, symbol: Self.interface("R", "s:R")),
                        .init(roles: .base, symbol: .init(kind: .other, name: "A", identifier: "s:A")),
                    ]
                ),
                .init(symbol: .init(kind: .other, name: "B", identifier: "s:B"), roles: .reference, line: 1, relations: [.init(roles: .base, symbol: Self.interface("Q", "s:Q"))]),
            ])
            #expect(found == ["s:P": [], "s:Q": ["s:P"]])
        }
    }
#endif
