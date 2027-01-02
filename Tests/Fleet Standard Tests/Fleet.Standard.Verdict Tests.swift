#if Command
    import Fleet
    import Fleet_Standard
    import Fleet_Test_Support
    import Testing

    @Suite(.instance)
    struct `Fleet.Standard.Verdict Tests` {
        typealias Standard = Fleet.Standard
        typealias Finding = Fleet.Standard.Finding

        static let text = """
            1.  Rows

               A row is a line.

            2.  Thanks to nobody

               Rows may be empty.
            """

        static let row = Standard.Clause.ID.section("1")
        static let other = Standard.Clause.ID.section("2")
        static let test = "Tests.`Row Tests`/`a row is read`()"
        static let shown = Standard.Shown(clauses: [row], tests: [test])
        static let omission = Standard.Omission(clauses: [other], reason: "advice", detail: "it asks nothing")

        static func evidence(
            passed: Swift.Set<Swift.String> = [test],
            count: Swift.Int = 1,
            entry: Standard.Shown = shown,
            closed: Swift.Set<Swift.String> = []
        ) -> Standard.Evidence {
            .init(
                declared: ["Table.Row.read(_:)", "Table.Row.empty"],
                passed: passed,
                executed: [entry: ["Table.Row.read(_:)": count]],
                closed: closed
            )
        }

        static func verdict(
            shown: [Standard.Shown] = [shown],
            omissions: [Standard.Omission] = [omission],
            text: Swift.String = text,
            evidence: Standard.Evidence = evidence()
        ) -> Standard.Verdict {
            .init(.init(document: .rfc("1"), shown: shown, omissions: omissions), text: text, evidence: evidence)
        }

        @Test
        func `a clause whose passing test runs public code is shown, and one with a reason is left out`() {
            #expect(Self.verdict() == .init(clauses: 2, shown: 1, omitted: [.advice: 1], findings: []))
        }

        @Test
        func `a clause that is neither shown nor left out is a finding`() {
            let verdict = Self.verdict(omissions: [])
            #expect(verdict.findings == [.open(.init(id: Self.other, title: "Thanks to nobody"))])
            #expect(!verdict.isGreen)
        }

        @Test(arguments: [("obsolete", "RFC 2 ends it"), ("another package", "owner/other"), ("advice", "it asks nothing"), ("not done yet", "owner/Issues#7")])
        func `each reason leaves a clause out, and without its detail it is a finding`(reason: Swift.String, detail: Swift.String) throws {
            let known = try #require(Standard.Reason(rawValue: reason))
            let full = Self.verdict(omissions: [.init(clauses: [Self.other], reason: reason, detail: detail)])
            #expect(full == .init(clauses: 2, shown: 1, omitted: [known: 1], findings: []))
            #expect(full.later == (known == .later ? 1 : 0))
            #expect(full.leftOut == (known == .later ? 0 : 1))
            let bare = Self.verdict(omissions: [.init(clauses: [Self.other], reason: reason)])
            #expect(bare.findings == [.unexplained(Self.other, reason: known)])
            #expect(bare.omitted.isEmpty)
        }

        @Test(arguments: ["later", "7", "#7", "Issues#7", "owner/Issues#0", "owner/Issues#7 and more"])
        func `not done yet needs one issue by its full name`(issue: Swift.String) {
            let verdict = Self.verdict(omissions: [.init(clauses: [Self.other], reason: "not done yet", detail: issue)])
            #expect(verdict.findings == [.unexplained(Self.other, reason: .later)])
        }

        @Test
        func `not done yet with a closed issue is a finding`() {
            let omission = Standard.Omission(clauses: [Self.other], reason: "not done yet", detail: "owner/Issues#7")
            let verdict = Self.verdict(omissions: [omission], evidence: Self.evidence(closed: ["owner/Issues#7"]))
            #expect(verdict.findings == [.closed(Self.other, issue: "owner/Issues#7")])
            #expect(verdict.later == 0)
        }

        @Test(arguments: ["", "too hard"])
        func `a reason that is none of the four is a finding`(reason: Swift.String) {
            #expect(Self.verdict(omissions: [.init(clauses: [Self.other], reason: reason)]).findings == [.unreasoned(Self.other, reason: reason)])
        }

        @Test
        func `a text without a clause is a finding`() {
            let empty = Standard.Verdict(clauses: 0, shown: 0, omitted: [:], findings: [.empty(.rfc("1"))])
            #expect(Self.verdict(shown: [], omissions: [], text: "No section is numbered here.") == empty)
        }

        @Test
        func `a clause that is stated twice or that the document does not have is a finding`() {
            let twice = Standard.Omission(clauses: [Self.row, Self.other], reason: "advice", detail: "it asks nothing")
            #expect(Self.verdict(omissions: [twice]).findings == [.repeated(Self.row)])
            let unknown = Standard.Omission(clauses: [Self.other, .rule("row")], reason: "advice", detail: "it asks nothing")
            #expect(Self.verdict(omissions: [unknown]).findings == [.unknown(.rule("row"))])
        }

        @Test
        func `a test that did not pass, or ran no public code, shows nothing`() {
            #expect(Self.verdict(evidence: Self.evidence(passed: [])).findings == [.unpassed(Self.test, clause: Self.row)])
            #expect(Self.verdict(evidence: Self.evidence(count: 0)).findings == [.unreached(Self.row)])
        }
    }

    extension `Fleet.Standard.Verdict Tests` {
        @Test
        func `what is left out adds up without what is only not done yet, at any size`() {
            #expect(Standard.Verdict(clauses: 9, shown: 0, omitted: [.advice: 2, .obsolete: 3, .later: 4], findings: []).leftOut == 5)
            #expect(Standard.Verdict(clauses: 9, shown: 0, omitted: [.advice: .max, .obsolete: 1], findings: []).leftOut == .max)
            #expect(Standard.Verdict(clauses: 9, shown: 0, omitted: [.later: 4], findings: []).leftOut == 0)
        }

        @Test
        func `an entry that names no clause shows none`() {
            let entry = Standard.Shown(clauses: [], tests: ["gone"])
            #expect(Self.verdict(shown: [Self.shown, entry]) == .init(clauses: 2, shown: 1, omitted: [.advice: 1], findings: []))
        }

        @Test(
            arguments: [
                (.empty(.rfc("1")), "no clause is read from the text of RFC 1, so nothing is shown"),
                (.open(.init(id: row, title: "Rows")), "section 1 (Rows): neither shown nor left out"),
                (.unknown(.rule("row")), "rule row: the document has no such clause"),
                (.repeated(row), "section 1: stated more than once"),
                (.unreached(row), "section 1: its tests run no public code of the package"),
                (.unpassed("a", clause: row), "section 1: the test \"a\" did not pass"),
                (
                    .unreasoned(row, reason: ""),
                    "section 1: left out without a reason; the reasons are \"obsolete\", \"another package\", \"advice\", \"not done yet\""
                ),
                (
                    .unreasoned(row, reason: "no"),
                    "section 1: \"no\" is no reason; the reasons are \"obsolete\", \"another package\", \"advice\", \"not done yet\""
                ),
                (.unexplained(row, reason: .later), "section 1: \"not done yet\" needs its open issue as the detail, such as \"owner/name#303\""),
                (.unexplained(row, reason: .elsewhere), "section 1: \"another package\" needs a detail"),
                (.closed(row, issue: "a/b#1"), "section 1: \"not done yet\", but a/b#1 is closed"),
            ] as [(Finding, Swift.String)]
        )
        func `each finding says what is wrong with which clause`(finding: Finding, text: Swift.String) {
            #expect(finding.description == text)
        }
    }
#endif
