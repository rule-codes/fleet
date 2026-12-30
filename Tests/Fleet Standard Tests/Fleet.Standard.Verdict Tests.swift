#if Command
    import Fleet
    import Fleet_Standard
    import Testing

    @Suite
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
        static let shown = Standard.Shown(clauses: [row], code: ["Table.Row.read"], tests: ["a row is read"])
        static let omission = Standard.Omission(clauses: [other], reason: "advice", detail: "it asks nothing")

        static func evidence(
            tests: [Swift.String] = ["Tests.`Row Tests`/`a row is read`()"],
            passed: Swift.Set<Swift.String> = ["Tests.`Row Tests`/`a row is read`()"],
            count: Swift.Int = 1,
            entry: Standard.Shown = shown,
            closed: Swift.Set<Swift.String> = []
        ) -> Standard.Evidence {
            .init(
                declared: ["Table.Row.read(_:)", "Table.Row.empty"],
                tests: tests,
                passed: passed,
                executed: [entry: ["Table.Row.read(_:)": count]],
                closed: closed
            )
        }

        static func verdict(
            shown: [Standard.Shown] = [shown],
            omissions: [Standard.Omission] = [omission],
            list: [Standard.Clause] = [],
            text: Swift.String? = text,
            evidence: Standard.Evidence = evidence()
        ) -> Standard.Verdict {
            .init(.init(document: "RFC 1", list: list, shown: shown, omissions: omissions), text: text, evidence: evidence)
        }

        @Test
        func `a clause with code that its passing test runs is shown, and one with a reason is left out`() {
            #expect(Self.verdict() == .init(clauses: 2, shown: 1, omitted: [.advice: 1], findings: []))
        }

        @Test
        func `a clause that is neither shown nor left out is a finding`() {
            let verdict = Self.verdict(omissions: [])
            #expect(verdict.findings == [.open(.init(id: Self.other, title: "Thanks to nobody"))])
            #expect(!verdict.isGreen)
        }

        @Test
        func `a clause without code or without a test is not shown`() {
            let codeless = Standard.Shown(clauses: [Self.row], code: [], tests: ["a row is read"])
            let testless = Standard.Shown(clauses: [Self.row], code: ["Table.Row.read"], tests: [])
            #expect(Self.verdict(shown: [codeless]) == .init(clauses: 2, shown: 0, omitted: [.advice: 1], findings: [.codeless(Self.row)]))
            #expect(Self.verdict(shown: [testless]) == .init(clauses: 2, shown: 0, omitted: [.advice: 1], findings: [.testless(Self.row)]))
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
        func `an empty list is a finding, with a text and without one`() {
            let empty = Standard.Verdict(clauses: 0, shown: 0, omitted: [:], findings: [.empty("RFC 1")])
            #expect(Self.verdict(shown: [], omissions: [], text: "No section is numbered here.") == empty)
            #expect(Self.verdict(shown: [], omissions: [], text: nil) == empty)
        }

        @Test
        func `a list by hand counts where no text gives one, and is a finding where the text does`() {
            let list = [Standard.Clause(id: Self.row, title: "rows"), .init(id: Self.other, title: "empty rows")]
            #expect(Self.verdict(list: list, text: nil).isGreen)
            #expect(Self.verdict(list: list, text: "No section is numbered here.").isGreen)
            #expect(Self.verdict(list: list).findings == [.handmade("RFC 1")])
        }

        @Test
        func `a clause that is stated twice or that the document does not have is a finding`() {
            let twice = Standard.Omission(clauses: [Self.row, Self.other], reason: "advice", detail: "it asks nothing")
            #expect(Self.verdict(omissions: [twice]).findings == [.repeated(Self.row)])
            let unknown = Standard.Omission(clauses: [Self.other, .rule("row")], reason: "advice", detail: "it asks nothing")
            #expect(Self.verdict(omissions: [unknown]).findings == [.unknown(.rule("row"))])
        }

        @Test
        func `a cited test exists once, passed, and ran the cited code`() {
            let (code, test) = ("Table.Row.read", "a row is read")
            #expect(Self.verdict(evidence: Self.evidence(tests: [])).findings == [.untested(test, clause: Self.row)])
            let two = Self.evidence(tests: ["Tests.One/`a row is read`()", "Tests.Two/`a row is read`()"])
            #expect(Self.verdict(evidence: two).findings == [.ambiguous(test, clause: Self.row)])
            #expect(Self.verdict(evidence: Self.evidence(passed: [])).findings == [.unpassed(test, clause: Self.row)])
            #expect(Self.verdict(evidence: Self.evidence(count: 0)).findings == [.unrun(code, clause: Self.row)])
        }

        @Test
        func `code that no longer exists is a finding, and an enum case only has to exist`() {
            let gone = Standard.Shown(clauses: [Self.row], code: ["Table.Row.rea"], tests: ["a row is read"])
            #expect(Self.verdict(shown: [gone], evidence: Self.evidence(entry: gone)).findings == [.undeclared("Table.Row.rea", clause: Self.row)])
            let constant = Standard.Shown(clauses: [Self.row], code: ["Table.Row.empty"], tests: ["a row is read"])
            #expect(Self.verdict(shown: [constant], evidence: Self.evidence(entry: constant)).isGreen)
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
            let entry = Standard.Shown(clauses: [], code: ["Gone"], tests: ["gone"])
            #expect(Self.verdict(shown: [Self.shown, entry]) == .init(clauses: 2, shown: 1, omitted: [.advice: 1], findings: []))
        }

        @Test(
            arguments: [
                (.empty("RFC 1"), "the list of RFC 1 holds no clause, so nothing is shown: write one by hand under \"list\""),
                (.handmade("RFC 1"), "the list of RFC 1 is read from the document itself: delete \"list\""),
                (.open(.init(id: row, title: "Rows")), "section 1 (Rows): neither shown nor left out"),
                (.unknown(.rule("row")), "rule row: the document has no such clause"),
                (.repeated(row), "section 1: stated more than once"),
                (.codeless(row), "section 1: shown without code"),
                (.testless(row), "section 1: shown without a test"),
                (.unreached(row), "section 1: its tests run no public code of the package"),
                (.undeclared("A.b", clause: row), "section 1: no public type, function, computed property or case A.b"),
                (.untested("a", clause: row), "section 1: no test \"a\""),
                (.ambiguous("a", clause: row), "section 1: more than one test \"a\"; write its suite and a slash before it"),
                (.unpassed("a", clause: row), "section 1: the test \"a\" did not pass"),
                (.unrun("A.b", clause: row), "section 1: its tests do not run A.b"),
                (
                    .unreasoned(row, reason: ""),
                    "section 1: left out without a reason; the reasons are \"obsolete\", \"another package\", \"advice\", \"not done yet\""
                ),
                (
                    .unreasoned(row, reason: "no"),
                    "section 1: \"no\" is no reason; the reasons are \"obsolete\", \"another package\", \"advice\", \"not done yet\""
                ),
                (.unexplained(row, reason: .later), "section 1: \"not done yet\" needs \"issue\", such as \"rule-codes/Issues#303\""),
                (.unexplained(row, reason: .elsewhere), "section 1: \"another package\" needs \"package\""),
                (.closed(row, issue: "a/b#1"), "section 1: \"not done yet\", but a/b#1 is closed"),
            ] as [(Finding, Swift.String)]
        )
        func `each finding says what is wrong with which clause`(finding: Finding, text: Swift.String) {
            #expect(finding.description == text)
        }
    }
#endif
