#if Command
    import Fleet
    import Fleet_Standard
    import Testing

    @Suite struct `Fleet.Standard.Tagged Tests` {
        typealias Standard = Fleet.Standard

        @Test func `a repository named after an RFC gives its document, and any other none`() {
            #expect(
                ["ietf-rfc-4180", "ietf-rfc-07", "ietf-rfc", "ietf-rfc-4180-csv", "iso-4180"].map { Standard.document(of: .init(owner: "rule-codes", name: $0)) } == ["RFC 4180", nil, nil, nil, nil]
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
                document: "RFC 1",
                tests: [("T.a()", ["section 1", "slow", "rule row"]), ("T.b()", ["rule row", "section 1", "section 2"]), ("T.c()", [])],
                excludes: [.init(what: ["section 3", "reading backwards"], reason: "advice", detail: "it asks nothing")]
            )
            #expect(
                standard.shown == [
                    .init(clauses: [.section("1"), .rule("row")], code: nil, tests: ["T.a()", "T.b()"]), .init(clauses: [.section("2")], code: nil, tests: ["T.b()"]),
                ]
            )
            #expect(standard.omissions == [.init(clauses: [.section("3")], reason: "advice", detail: "it asks nothing", words: ["reading backwards"])])
        }

        @Test func `a named clause is shown when its test passed and ran public code, and is a finding otherwise`() {
            let entry = Standard.Shown(clauses: [.section("1"), .rule("row")], code: nil, tests: ["T.a()"])
            func findings(_ executed: [Swift.String: Swift.Int], passed: Swift.Set<Swift.String> = ["T.a()"]) -> [Standard.Finding] {
                Standard.Verdict(
                    .init(document: "Table", list: entry.clauses.map { .init(id: $0, title: "") }, shown: [entry]),
                    text: nil,
                    evidence: .init(declared: ["Table.Row.read(_:)", "Table.Row.count"], tests: ["T.a()", "U.T.a()"], passed: passed, executed: [entry: executed])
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
