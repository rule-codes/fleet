#if Command
    import Fleet
    import Fleet_Standard
    import Testing

    @Suite
    struct `Fleet.Standard Tests` {
        @Test
        func `the document is read at its place at rfc-editor`() {
            #expect(Fleet.Standard(document: "RFC 4180").place == "https://www.rfc-editor.org/rfc/rfc4180.txt")
        }

        @Test
        func `what is left out has its reason, and only what is not done yet an issue`() {
            let standard = Fleet.Standard(
                document: "RFC 4180",
                omissions: [
                    .init(clauses: [.section("1")], reason: "advice", detail: "it asks nothing"),
                    .init(clauses: [.rule("TEXTDATA")], reason: "not done yet", detail: "owner/Issues#7"),
                    .init(clauses: [.section("2")], reason: "no wish", detail: "a"),
                    .init(clauses: [.section("3")], reason: ""),
                ]
            )
            #expect(standard.omissions.map(\.issue) == [nil, "owner/Issues#7", nil, nil])
            #expect(standard.omissions.map(\.isExplained) == [true, true, false, false])
        }

        @Test(arguments: ["2.1", "part 2", "section 2 3", ""])
        func `a clause is a section or a rule with one name`(text: Swift.String) {
            #expect(Fleet.Standard.Clause.ID(text) == nil)
        }
    }
#endif
