#if Command
    import Fleet
    import Fleet_Standard
    import Testing

    @Suite
    struct `Fleet.Standard Tests` {
        @Test
        func `the file names the document, what is shown and what is left out`() throws(Fleet.Error) {
            let text = """
                {
                  "document": "RFC 4180",
                  "shown": [{"clauses": ["section 2", "rule file"], "code": ["Document"], "tests": ["a file is read"]}],
                  "left out": [
                    {"clauses": ["section 1"], "reason": "advice", "why": "it asks nothing"},
                    {"clauses": ["section 3"], "reason": "another package", "package": "owner/media"},
                    {"clauses": ["rule TEXTDATA"], "reason": "not done yet", "issue": "owner/Issues#7"},
                    {"clauses": ["section 5"], "reason": "not done yet", "why": "no issue"}
                  ]
                }
                """
            let standard = try Fleet.Standard(parsing: text)
            #expect(standard.number == 4180)
            #expect(standard.shown == [.init(clauses: [.section("2"), .rule("file")], code: ["Document"], tests: ["a file is read"])])
            #expect(
                standard.omissions == [
                    .init(clauses: [.section("1")], reason: "advice", detail: "it asks nothing"),
                    .init(clauses: [.section("3")], reason: "another package", detail: "owner/media"),
                    .init(clauses: [.rule("TEXTDATA")], reason: "not done yet", detail: "owner/Issues#7"),
                    .init(clauses: [.section("5")], reason: "not done yet"),
                ]
            )
            #expect(standard.omissions.map(\.issue) == [nil, nil, "owner/Issues#7", nil])
        }

        @Test
        func `a sold document has its list by hand and no number`() throws(Fleet.Error) {
            let standard = try Fleet.Standard(parsing: #"{"document": "ISO 8601-1:2019", "list": [{"clause": "section 5.2", "says": "dates"}]}"#)
            #expect(standard.number == nil)
            #expect(standard.clauses(in: nil) == [.init(id: .section("5.2"), title: "dates")])
        }

        @Test(
            arguments: [
                "[", "{}", #"{"document": "RFC 1", "left": []}"#, #"{"document": "RFC 1", "shown": [{"code": ["A"]}]}"#,
                #"{"document": "RFC 1", "shown": [{"clauses": ["2"]}]}"#,
            ]
        )
        func `a file that cannot be read is refused`(text: Swift.String) {
            #expect(throws: Fleet.Error.self) { try Fleet.Standard(parsing: text) }
        }
    }

    extension `Fleet.Standard Tests` {
        @Test
        func `what a file leaves unsaid is read as nothing`() throws(Fleet.Error) {
            let standard = try Fleet.Standard(
                parsing: #"{"document": "RFC 1", "shown": [{"clauses": ["section 1"]}], "left out": [{"clauses": ["section 2"], "reason": "no wish", "why": "a"}, {"clauses": ["section 3"]}]}"#
            )
            #expect(standard.shown == [.init(clauses: [.section("1")], code: [], tests: [])])
            #expect(standard.omissions == [.init(clauses: [.section("2")], reason: "no wish"), .init(clauses: [.section("3")], reason: "")])
            #expect(standard.omissions.map(\.isExplained) == [false, false])
        }

        @Test(arguments: ["2.1", "part 2", "section 2 3", ""])
        func `a clause is a section or a rule with one name`(text: Swift.String) {
            #expect(Fleet.Standard.Clause.ID(text) == nil)
        }
    }
#endif
