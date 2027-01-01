#if Command
    import Fleet
    import Fleet_Standard
    import Testing

    @Suite
    struct `Fleet.Standard.Evidence Tests` {
        @Test(
            arguments: [
                ("IETF.RFC.`4180`.Reader.read<A>(_:record:)", "IETF.RFC.4180.Reader.read(_:record:)"),
                ("static IETF.RFC.`4180`.Document.coder.getter", "IETF.RFC.4180.Document.coder.getter"),
                ("closure #1 in static IETF.RFC.`4180`.Record.needsQuotes(_:separator:)", "IETF.RFC.4180.Record.needsQuotes(_:separator:)"),
                ("implicit closure #2 in implicit closure #1 in Table.Row<A, B>.end()", "Table.Row.end()"),
                ("variable initialization expression of Table.Format.ending", "Table.Format.ending"),
            ]
        )
        func `a function is read from the name the compiler gives it`(demangled: Swift.String, name: Swift.String) {
            #expect(Fleet.Standard.Evidence.function(demangled) == name)
        }

        @Test
        func `a name holds what is inside it and not what only begins like it`() {
            #expect(Fleet.Standard.Evidence.holds("Table.Row.read(_:)", "Table.Row"))
            #expect(Fleet.Standard.Evidence.holds("Table.Row.read(_:)", "Table.Row.read"))
            #expect(!Fleet.Standard.Evidence.holds("Table.Rows.read(_:)", "Table.Row"))
        }
    }

    extension `Fleet.Standard.Evidence Tests` {
        @Test(arguments: [("Set<Array<Int>>.map(_:)", "Set.map(_:)"), ("a() in b() in c()", "c()"), ("(_:)", "(_:)"), ("", "")])
        func `generic arguments at any depth and all that a function stands in are left out`(demangled: Swift.String, name: Swift.String) {
            #expect(Fleet.Standard.Evidence.function(demangled) == name)
        }

        @Test
        func `a clause is reached by public code of the package that ran, and by nothing else`() {
            let shown = Fleet.Standard.Shown(clauses: [.section("1")], tests: ["a"])
            func evidence(_ counts: [Swift.String: Swift.Int]) -> Fleet.Standard.Evidence {
                .init(declared: ["Row.read(_:)"], executed: [shown: counts])
            }
            #expect(evidence(["Row.read(_:)": 0, "Row.read(_:at:)": 2]).isReached(by: shown))
            #expect(!evidence(["Row.read(_:)": 0]).isReached(by: shown))
            #expect(!evidence(["Row.write(_:)": 1]).isReached(by: shown))
            #expect(!Fleet.Standard.Evidence(declared: ["Row.read(_:)"]).isReached(by: shown))
        }
    }
#endif
