#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Conformances.Settling Tests` {
        typealias Settling = Fleet.Application.Conformances.Settling

        @Test
        func `a target is built in the copy itself when it can be built and no library product holds it`() throws {
            let dump = #"""
                {"products": [
                    {"type": {"library": ["automatic"]}},
                    {"type": {"library": ["automatic"]}, "targets": ["Kit"]}
                ], "targets": [
                    {"type": "regular"},
                    {"name": "Untyped"},
                    {"name": "Bare", "type": "regular"},
                    {"name": "Held", "type": "regular"},
                    {"name": "Kit", "type": "regular", "dependencies": [{"byName": ["Held", null]}, {"byName": ["Outside", null]}]}
                ]}
                """#
            #expect(try Settling.others(dumped: dump) == ["Bare"])
            #expect(try Settling.others(dumped: "{}").isEmpty)
        }

        @Test
        func `a manifest that evaluates to no JSON is refused`() {
            #expect {
                try Settling.others(dumped: "no")
            } throws: {
                "\($0)".contains("the evaluated manifest is not JSON")
            }
        }
    }
#endif
