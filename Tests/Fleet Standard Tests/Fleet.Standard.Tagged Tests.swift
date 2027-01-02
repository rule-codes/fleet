#if Command
    import Fleet
    import Fleet_Standard
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Fleet.Standard.Tagged Tests` {
        typealias Standard = Fleet.Standard

        @Test func `a repository named after an RFC or the HTML standard gives its document, and of any other the text is unread`() {
            #expect(
                ["ietf-rfc-4180", "ietf-rfc-07", "ietf-rfc-4180-csv", "iso-4180", "whatwg-html"].map { Standard.Document(of: .init(owner: "rule-codes", name: $0)) }
                    == [.rfc("4180"), .unread("ietf-rfc-07"), .unread("ietf-rfc-4180-csv"), .unread("iso-4180"), .html]
            )
        }

        @Test(arguments: [
            ("extension Tag {\n    @Tag static var `section 2.1`: Self\n}", true), ("extension Tag { @Tag static var `rule non-escaped`: Self }", true),
            ("extension Tag { @Tag static var slow: Self }", false), ("extension Tag { @Tag static var `section`: Self }", false), ("let `section 2`: Int", false), ("", false),
        ]) func `a source asks for the check where it declares a tag for a clause`(_ source: Swift.String, _ asks: Swift.Bool) {
            #expect(Standard.isTagged(source) == asks)
        }

        @Test func `clauses with the same tests are one entry, whose code is what the tests run`() {
            let standard = Standard(
                document: .rfc("1"),
                tests: [("T.a()", ["section 1", "slow", "rule row", "chapter 1"]), ("T.b()", ["rule row", "section 1", "section 2"]), ("T.c()", [])],
                excludes: [.init(what: ["section 3", "reading backwards"], reason: "advice", detail: "it asks nothing")]
            )
            #expect(
                standard.shown == [
                    .init(clauses: [.section("1"), .rule("row")], tests: ["T.a()", "T.b()"]), .init(clauses: [.section("2")], tests: ["T.b()"]),
                ]
            )
            #expect(standard.omissions == [.init(clauses: [.section("3")], reason: "advice", detail: "it asks nothing", words: ["reading backwards"])])
        }

        @Test func `a named clause is shown when its test passed and ran public code, and is a finding otherwise`() {
            let entry = Standard.Shown(clauses: [.section("1"), .rule("row")], tests: ["T.a()"])
            func findings(_ executed: [Swift.String: Swift.Int], passed: Swift.Set<Swift.String> = ["T.a()"]) -> [Standard.Finding] {
                Standard.Verdict(
                    .init(document: .rfc("1"), shown: [entry]),
                    text: "1.  Rows\n\n   row = 1*cell\n",
                    evidence: .init(declared: ["Table.Row.read(_:)", "Table.Row.count"], passed: passed, executed: [entry: executed])
                ).findings
            }
            #expect(findings(["Table.Row.read(_:)": 1]).isEmpty)
            #expect(findings(["Table.Row.count.getter": 2, "Table.Row.read(_:)": 0]).isEmpty)
            let none: [Standard.Finding] = [.unreached(.section("1")), .unreached(.rule("row"))]
            #expect(findings(["Table.Row.read(_:)": 0, "Table.Row.hidden()": 4]) == none)
            #expect(findings([:]) == none)
            #expect(findings(["Table.Row.read(_:)": 1], passed: []) == [.unpassed("T.a()", clause: .section("1"))])
        }
    }
#endif
