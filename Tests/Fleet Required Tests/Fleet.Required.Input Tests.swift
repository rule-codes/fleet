#if Command
    import Compiler
    import Compiler_Symbol_Graph
    import Fleet
    import Compiler_Symbol_Index
    import Text
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.Input Tests` {
        static func input(_ relationships: [Compiler.Symbol.Relationship] = [], records: [Swift.String: [Compiler.Symbol.Index.Occurrence]] = [:]) -> Fleet.Required.Input {
            .init(
                root: "/kit",
                targets: [],
                graphs: [.init(module: "Kit", symbols: [], relationships: relationships)],
                sources: ["A.swift": ""],
                tests: ["T.swift": ""],
                records: records
            )
        }

        @Test func `the modules are Swift and those of the protocols the package conforms to`() {
            let input = Self.input([
                .init(kind: "conformsTo", source: "a", target: "b", fallback: "Other.P"), .init(kind: "conformsTo", source: "a", target: "c"),
                .init(kind: "memberOf", source: "a", target: "d", fallback: "Third.T"),
            ])
            #expect(input.modules == ["Swift", "Other"])
        }

        @Test func `a candidate for a law suite is a function outside the standard library that a file of the package uses`() {
            func use(_ identifier: Swift.String, _ kind: Compiler.Symbol.Index.Symbol.Kind = .function) -> Compiler.Symbol.Index.Occurrence {
                .init(symbol: .init(kind: kind, name: "", identifier: identifier), roles: .reference, line: 1)
            }
            let records = [
                "A.swift": [use("s:3Kit1f"), use("s:Sa1f"), use("s:s1f"), use("s:7Testing1f"), use("c:@F@f")], "T.swift": [use("s:3Kit1g"), use("s:3Kit1P", .interface)],
                "Other.swift": [use("s:3Kit1h")],
            ]
            #expect(Self.input(records: records).candidates == ["s:3Kit1f", "s:3Kit1g"])
        }
    }
#endif
