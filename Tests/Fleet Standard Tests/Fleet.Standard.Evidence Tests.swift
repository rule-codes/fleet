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

        @Test
        func `a test is named by its function, or with its suite`() {
            let tests = ["Tests.`Row Tests`/`a row (short) is read`(text:)", "Tests.Unit/empty()", "Tests.Edge/empty()"]
            let evidence = Fleet.Standard.Evidence(declared: [], tests: tests)
            #expect(evidence.named("a row (short) is read") == [tests[0]])
            #expect(evidence.named("empty") == [tests[1], tests[2]])
            #expect(evidence.named("Edge/empty") == [tests[2]])
            #expect(evidence.named("mpty").isEmpty)
        }
    }

    extension `Fleet.Standard.Evidence Tests` {
        @Test(arguments: [("Set<Array<Int>>.map(_:)", "Set.map(_:)"), ("a() in b() in c()", "c()"), ("(_:)", "(_:)"), ("", "")])
        func `generic arguments at any depth and all that a function stands in are left out`(demangled: Swift.String, name: Swift.String) {
            #expect(Fleet.Standard.Evidence.function(demangled) == name)
        }

        @Test
        func `a test named without its parameters is found by its whole name`() {
            let evidence = Fleet.Standard.Evidence(declared: [], tests: ["Tests.Unit/testEmpty", "Tests.Unit/odd)"])
            #expect(evidence.named("testEmpty") == ["Tests.Unit/testEmpty"])
            #expect(evidence.named("odd)") == ["Tests.Unit/odd)"])
        }

        @Test
        func `code counts as run unless each of its counts is zero`() {
            let shown = Fleet.Standard.Shown(clauses: [.section("1")], code: ["Row.read"], tests: ["a"])
            func evidence(_ counts: [Swift.String: Swift.Int]) -> Fleet.Standard.Evidence {
                .init(declared: ["Row.read"], tests: [], executed: [shown: counts])
            }
            #expect(!evidence(["Row.read(_:)": 0]).isRun("Row.read", by: shown))
            #expect(evidence(["Row.read(_:)": 0, "Row.read(_:at:)": 2]).isRun("Row.read", by: shown))
            #expect(evidence(["Row.write(_:)": 0]).isRun("Row.read", by: shown))
            #expect(Fleet.Standard.Evidence(declared: [], tests: []).isRun("Row.read", by: shown))
        }
    }
#endif
