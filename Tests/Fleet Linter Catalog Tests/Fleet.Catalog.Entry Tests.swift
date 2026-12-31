#if Command
    import Lint
    import Lint_Place
    import Fleet
    import Fleet_Linter_Catalog
    import Fleet_Policy
    import Testing

    @Suite(.tested) struct `Fleet.Catalog.Entry Tests` {
        static func rule(_ controls: [Lint.Rule.Control], says message: Swift::String = "[made up] [ONE-1]: keep it. More.", definition: Guidance.Rule<Lint.Place>? = nil) -> Lint.Rule {
            Lint.Rule(
                id: "made up",
                default: .warning,
                definition: definition,
                controls: controls,
                observe: { (source: borrowing Lint.Source.Parsed, severity) in
                    let text = "\(source.tree)"
                    let isAway = text.contains("away") || source.path.portable.hasPrefix("Tests/") && text.contains("here")
                    let place = Source.Location(fileID: source.path.portable, line: 1, column: 1)
                    return Lint.Rule.Observation(
                        findings: text.contains("bad")
                            ? [Diagnostic.Record(location: place, severity: severity, identifier: "made up", message: message)] : [],
                        coverage: .measured,
                        applicability: isAway ? .inapplicable : .applicable
                    )
                }
            )
        }

        static func control(_ source: Swift::String, _ path: Path::Path = "Sources/Kit/Kit.swift", _ expectation: Lint.Rule.Control.Expectation = .clean) -> Lint.Rule.Control {
            .init(id: "made up", source: source, path: path, expectation: expectation)
        }

        static func entry(message: Swift::String?) -> Fleet.Catalog.Entry {
            .init(id: "made up", severity: .warning, message: message, written: [.source], kinds: [.source], examples: [])
        }

        @Test(.tested) func `a rule takes its kinds and its message from the controls that give a finding`() {
            let entry = Fleet.Catalog.Entry(
                .enable(
                    Self.rule([
                        Self.control("let good = 1"), Self.control("let nothing = 1", "Tests/Kit Tests/Kit Tests.swift", .findings(1)),
                        Self.control("let bad = \"here\"", "Sources/Kit/Kit.swift", .findings(1)), Self.control("let bad = 2"),
                        Self.control("let away = 1"),
                    ])
                )
            )
            #expect(entry.written == [.source])
            #expect(entry.kinds == [.source, .manifest])
            #expect(entry.message == "[made up] [ONE-1]: keep it. More.")
            #expect(entry.examples.map(\.source) == ["let good = 1"])
            #expect(entry.brief == "made up (warning): keep it.")
            #expect(entry.applies)
        }

        @Test(.tested) func `a severity that a list gives a rule takes the place of its own`() {
            let entry = Fleet.Catalog.Entry(.override(Self.rule([Self.control("let good = 1")]), severity: .error))
            #expect(entry.severity == .error)
            #expect(entry.message == nil)
            #expect(entry.brief == "made up (error): not stated")
        }

        @Test(.tested) func `a rule with no control that gives a finding is of the kinds of its examples`() {
            let entry = Fleet.Catalog.Entry(.enable(Self.rule([Self.control("let good = 1", "Tests/Kit Tests/Kit Tests.swift")])))
            #expect(entry.written == [.test])
            #expect(entry.kinds == [.test])
            #expect(!Fleet.Catalog.Entry(.enable(Self.rule([]))).applies)
        }

        static func definition(_ check: Guidance.Rule<Lint.Place>.Check, examples: [Guidance.Rule<Lint.Place>.Example] = []) -> Guidance.Rule<Lint.Place> {
            .init("wanted thing", statement: "It is made once.", reason: nil, basis: .judgement(nil), fix: nil, applies: .directory("Sources"), check: check, examples: examples)
        }

        @Test(.tested) func `code that a rule misses is no example of what it passes`() {
            let missed: Guidance.Rule<Lint.Place>.Example = .missed("odd", at: "Sources/Kit/Kit.swift", why: "not read", "let odd = 1")
            let rule = Self.rule(
                [Self.control("let good = 1"), Self.control("let odd = 1")],
                definition: Self.definition(.none(why: "a person judges it"), examples: [missed])
            )
            #expect(Fleet.Catalog.Entry(.enable(rule)).examples.map(\.source) == ["let good = 1"])
        }

        @Test(.tested) func `the short form names the rules of another kind of file apart, and counts those that do not apply`() {
            let found = Self.rule([Self.control("let good = 1"), Self.control("let bad = 1", "Sources/Kit/Kit.swift", .findings(1))])
            #expect(
                Fleet.Catalog([.enable(found), .enable(Self.rule([]))]).brief(of: "rule", for: [.manifest]) == [
                    "bundle rule: 1 of 2 rules give findings in a manifest file; 1 that do not apply in this repository are left out",
                    "",
                    "== 1 rules written for another kind of file that give findings in a manifest file too",
                    "",
                    "made up (warning): keep it.",
                ]
            )
        }

        @Test(.tested) func `only a rule whose check is wanted gives an entry for it, and without examples it holds for every kind of file`() throws {
            #expect(Fleet.Catalog.Entry(wanted: Self.definition(.none(why: "a person judges it"))) == nil)
            let entry = try #require(Fleet.Catalog.Entry(wanted: Self.definition(.wanted(issue: "a/b#1"))))
            #expect(entry.kinds == Swift::Set(Fleet.Source.Kind.allCases))
            #expect(entry.applies)
            #expect(entry.waiting == ["- wanted thing: It is made once.", "  Check wanted: a/b#1"])
        }

        @Test(.tested) func `the examples of a rule whose check is wanted are those that pass`() throws {
            let examples: [Guidance.Rule<Lint.Place>.Example] = [
                .breach("twice", at: "Sources/Kit/Kit.swift", "let a = 1\nlet a = 1"), .passes("once", at: "Sources/Kit/Kit.swift", "let a = 1"),
            ]
            let entry = try #require(Fleet.Catalog.Entry(wanted: Self.definition(.wanted(issue: "a/b#1"), examples: examples)))
            #expect(entry.examples.map(\.source) == ["let a = 1"])
        }

        @Test(.tested) func `a rule that has its check waits for none, and one without a statement says so`() {
            #expect(Self.entry(message: "keep it.").waiting.isEmpty)
            let entry = Fleet.Catalog.Entry(id: "made up", severity: .warning, message: nil, wanted: "a/b#1", written: [], kinds: [], examples: [])
            #expect(entry.waiting == ["- made up: not stated", "  Check wanted: a/b#1"])
        }

        @Test(.tested) func `the stated rules are those of the policy`() {
            #expect(!Fleet.Catalog.stated.isEmpty)
            #expect(Fleet.Catalog.stated.map(\.id) == Fleet.Policy.tested.definitions.map(\.id))
        }

        @Test(.tested) func `an example of the kind the rule is written for, without facts and not flagged elsewhere, comes first`() {
            let flagged = Self.control("let bad = 1", "Sources/Kit/Kit.swift", .findings(1))
            let licensed = Lint.Rule.Control(id: "made up", source: "let licensed = 1", path: "Sources/Kit/Kit.swift", expectation: .clean, license: .absent)
            let entry = Fleet.Catalog.Entry(
                .enable(Self.rule([licensed, Self.control("let tested = 1", "Tests/Kit Tests/Kit Tests.swift"), Self.control("let first = 1"), Self.control("let second = 1"), flagged]))
            )
            #expect(entry.examples.map(\.source) == ["let first = 1", "let second = 1", "let tested = 1", "let licensed = 1"])
        }

        @Test(.tested) func `the lines for a kind of file show an example of that kind`() {
            let controls = [
                Self.control("let bad = 1", "Sources/Kit/Kit.swift", .findings(1)), Self.control("let good = 1"),
                Self.control("let tested = 1", "Tests/Kit Tests/Kit Tests.swift"),
            ]
            let catalog = Fleet.Catalog([.enable(Self.rule(controls))])
            #expect(catalog.lines(for: .test).filter { $0.hasPrefix("  passes") } == ["  passes, as Tests/Kit Tests/Kit Tests.swift:"])
            #expect(catalog.lines(for: .manifest).filter { $0.hasPrefix("  passes") } == ["  passes, as Sources/Kit/Kit.swift:"])
        }

        @Test(
            .tested,
            arguments: [
                ("[made up] [ONE-1]: keep it. More.", "[ONE-1]", "keep it."), ("[made up]: keep it", nil, "keep it"), ("keep it. More.", nil, "keep it."),
                ("[made up", nil, "[made up"), ("[made up] keep it", nil, "[made up] keep it"), ("[made up] a\nb: keep it", nil, "[made up] a\nb: keep it"),
            ]
        )
        func `a message is a rule, a citation and a sentence`(message: Swift::String, citation: Swift::String?, statement: Swift::String) {
            let entry = Self.entry(message: message)
            #expect(entry.citation == citation)
            #expect(entry.statement == statement)
        }

        @Test(.tested) func `a citation has at most 80 characters`() {
            let most = Swift::String(repeating: "a", count: 80)
            #expect(Self.entry(message: "[made up] \(most): keep it").citation == most)
            #expect(Self.entry(message: "[made up] a\(most): keep it").citation == nil)
            #expect(Self.entry(message: nil).citation == nil)
            #expect(Self.entry(message: nil).statement == nil)
        }

        @Test(
            .tested,
            arguments: [
                ("a (b. C) d. E", "a (b. C) d."), ("a) b. C", "a) b."), ("a (b (c. D) e. F) g. H", "a (b (c. D) e. F) g."), ("a.b. C", "a.b."),
                ("a, etc. B. C", "a, etc. B."), ("a vs. B. C", "a vs. B."), ("Cf. A. B", "Cf. A."), ("a. b. C", "a. b."), ("a.  ", "a."), ("a", "a"), ("", ""), ("a.B", "a.B"),
            ]
        )
        func `a sentence ends before a capital, and not in parentheses or after an abbreviation`(text: Swift::String, sentence: Swift::String) {
            #expect(Self.entry(message: text).statement == sentence)
        }
    }
#endif
