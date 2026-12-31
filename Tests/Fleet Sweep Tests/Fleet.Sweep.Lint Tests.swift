#if Command
    import Git
    import JSON
    import Fleet
    import Fleet_Policy
    import Sweep
    import Testing

    @testable import Fleet_Sweep

    @Suite(.tested) struct `Fleet.Sweep.Lint Tests` {
        let sha = Git.Object.ID(rawValue: "000000000000000000000000000000000000000a")!

        func lint(_ report: Swift.String) throws -> Fleet.Sweep.Lint { .init(report: try JSON.parse(report), root: "/w/a/") }

        @Test func `a report without measurements is not complete and counts nothing`() throws {
            let lint = try lint("{}")
            #expect(!lint.complete)
            #expect(lint.findings.isEmpty)
            #expect(lint.reason == "")
            #expect(lint.total == 0)
        }

        @Test func `a package is measured where its report is complete and the lint did not end with 2`() throws {
            func isMeasured(_ report: Swift.String, _ source: Swift.Int) throws -> Swift.Bool {
                try lint(report).line(name: "a", owner: "stack", sha: sha, source: source, package: 0, first: "", packageFirst: "", seconds: 1).measured
            }
            let clean = #"{"measurements": [{"engine": "t", "verdict": {"state": "clean"}}]}"#
            #expect(try isMeasured(clean, 0))
            #expect(try isMeasured(clean, 1))
            #expect(try !isMeasured(clean, 2))
            #expect(try !isMeasured("{}", 0))
        }

        @Test func `a finding without a rule is unknown, and errors and warnings of one rule count together`() throws {
            let lint = try lint(
                #"""
                {"measurements": [
                  {"engine": "t", "verdict": {"state": "findings", "findings": [
                    {"severity": "error"}, {"severity": "warning"}, {"severity": "note"}, {"severity": "warning", "identifier": "bare"}
                  ]}, "suppressions": [{}]}
                ]}
                """#
            )
            #expect(lint.counted == ["t unknown": 2, "t bare": 1])
            #expect(lint.total == 3)
            #expect(lint.rules.map { "\($0.rule) \($0.severity) \($0.findings)" } == ["bare warning 1", "unknown error 1", "unknown note 1", "unknown suppressed 1", "unknown warning 1"])
            #expect(!lint.needsDependencies)
        }

        @Test func `a finding of a rule about dependencies needs them`() throws {
            let rule = "foundation import"
            let finding = "{\"severity\": \"warning\", \"rule\": {\"token\": \"\(rule)\"}}"
            let products = Fleet.Policy.current.tokens(on: .dependency)
            let named = try #require(products.sorted().first)
            let other = try lint("{\"measurements\": [{\"engine\": \"swift-linter\", \"verdict\": {\"findings\": [\(finding.replacing(rule, with: "none such"))]}}]}")
            #expect(!other.needsDependencies)
            let needed = try lint("{\"measurements\": [{\"engine\": \"swift-linter\", \"verdict\": {\"findings\": [\(finding.replacing(rule, with: named))]}}]}")
            #expect(needed.needsDependencies)
            let elsewhere = try lint("{\"measurements\": [{\"engine\": \"swiftlint\", \"verdict\": {\"findings\": [\(finding.replacing(rule, with: named))]}}]}")
            #expect(!elsewhere.needsDependencies)
        }

        @Test func `a reading adds what one tool counted twice, and a total past the largest number stays the largest`() throws {
            var lint = try lint("{}")
            lint.findings = [(tool: "t", count: 2), (tool: "t", count: 3)]
            #expect(lint.line(name: "a", owner: "o", sha: sha, source: 0, package: 0, first: "", packageFirst: "", seconds: 1).findings == ["t": 5])
            lint.findings = [(tool: "t", count: .max), (tool: "u", count: 1)]
            #expect(lint.total == .max)
        }

        @Test func `two lints are equal only when each part is`() throws {
            let base = try lint(#"{"measurements": [{"engine": "t", "verdict": {"findings": [{"severity": "warning", "fileID": "A.swift"}, {"severity": "note"}]}}]}"#)
            #expect(base == base)
            var others = Swift.Array(repeating: base, count: 7)
            others[0].findings = [(tool: "t", count: 9)]
            others[1].notes = [(tool: "u", count: 1)]
            others[2].rules = []
            others[3].unmeasured = ["t"]
            others[4].measurements = 9
            others[5].reason = "else"
            others[6].sites = []
            for other in others { #expect(base != other) }
        }

        @Test func `a site is kept in the repository's own words, also from Windows and without a place`() throws {
            let lint = try lint(
                #"""
                {"measurements": [{"engine": "t", "verdict": {"findings": [
                  {"severity": "error", "rule": {"token": "r"}, "fileID": "Sources\\A.swift", "message": "m"},
                  {"severity": "error", "rule": {"token": "r"}, "fileID": "/w/a/Sources/B.swift", "line": "2", "column": "3", "message": "n"},
                  {"severity": "error", "rule": {"token": "r"}, "fileID": "", "message": "nowhere"}
                ]}}]}
                """#
            )
            #expect(lint.sites.map { "\($0.file):\($0.line):\($0.column) \($0.message)" } == ["Sources/A.swift:0:0 m", "Sources/B.swift:2:3 n"])
        }

        @Test func `the id of a lint holds the revisions of its packages, and lines without a path or an object count as they are`() {
            let id = Fleet.Sweep.Lint.Identity.id(listing: "", revisions: ["lint": "1", "source": "2"], rules: [])
            #expect(id != Fleet.Sweep.Lint.Identity.id(listing: "", revisions: ["lint": "1", "source": "3"], rules: []))
            #expect(id == Fleet.Sweep.Lint.Identity.id(listing: "no tab\n", revisions: ["lint": "1", "source": "2", "other": "9"], rules: []))
            #expect(id != Fleet.Sweep.Lint.Identity.id(listing: "\tPackage.swift\n", revisions: ["lint": "1", "source": "2"], rules: []))
            #expect(Fleet.Sweep.Lint.Identity.title("t", of: ["b", "a", "b", "c"], at: ["a": "1", "b": "2"]) == "t\na\t1\nb\t2")
        }
    }
#endif
