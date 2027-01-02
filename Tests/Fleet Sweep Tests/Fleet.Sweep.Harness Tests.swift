#if Command
    import Git
    import JSON
    import Fleet
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Sweep

    @Suite(.instance) struct `Fleet.Sweep.Harness Tests` {
        static func lint(forwarders: Int, bare: Int = 0, measured: Bool = true) throws -> Fleet.Sweep.Lint {
            let findings =
                Array(repeating: #"{"severity": "warning", "rule": {"token": "forwarder"}}"#, count: forwarders)
                + Array(repeating: #"{"severity": "error", "rule": {"token": "bare"}}"#, count: bare)
                + [#"{"severity": "note", "rule": {"token": "prose"}}"#]
            let other = measured ? #"{"state": "clean"}"# : #"{"state": "unmeasured", "reasons": []}"#
            return Fleet.Sweep.Lint(
                report: try JSON.parse(
                    #"{"measurements": [{"engine": "swift-linter", "verdict": {"state": "findings", "findings": [\#(findings.joined(separator: ","))]}}, {"engine": "swiftlint", "verdict": \#(other)}]}"#
                ),
                root: "/w/fleet/a"
            )
        }

        static func verdict(
            tool: String = "fix",
            before: Fleet.Sweep.Lint,
            after: Fleet.Sweep.Lint,
            changed: Bool = true,
            refused: Bool = false,
            interface: String = "",
            state: String = "green"
        ) -> Fleet.Sweep.Harness.Verdict {
            .init(tool: tool, before: before, after: after, changed: changed, refused: refused, interface: interface, state: state, detail: "it fails")
        }

        @Test func `a change is kept when it built, every lint was measured, no rule rose and the count fell`() throws {
            let before = try Self.lint(forwarders: 3)
            let after = try Self.lint(forwarders: 1)
            let kept = Self.verdict(before: before, after: after, interface: "same")
            #expect(kept.verdict == "kept")
            #expect(kept.reason == "built and tested")
            let line = kept.line(
                name: "a",
                sha: Git.Object.ID(rawValue: "000000000000000000000000000000000000000a"),
                tool: "fix",
                part: "harness-1",
                before: before,
                after: after,
                state: "green",
                interface: "same"
            )
            #expect(
                line.serialize()
                    == #"{"name":"a","sha":"000000000000000000000000000000000000000a","tool":"fix","part":"harness-1","verdict":"kept","reason":"built and tested","before":3,"after":1,"tried":1,"state":"green","rose":[],"api":"same","rules_before":{"swift-linter forwarder":3},"rules_after":{"swift-linter forwarder":1}}"#
            )
            #expect(Self.verdict(before: before, after: after, state: "excepted").reason == "built; its tests are an exception of the platform")
            #expect(Self.verdict(before: before, after: after, state: "offplatform").reason == "built; this platform is not one of the package's")
        }

        @Test func `the verdict's checks come in order, and a discarded change keeps the counts before it`() throws {
            let before = try Self.lint(forwarders: 3)
            let fewer = try Self.lint(forwarders: 1)
            #expect(Self.verdict(before: before, after: fewer, changed: false, refused: true).reason == "other repositories use it; retire needs the uses of the whole fleet")
            #expect(Self.verdict(before: before, after: before, changed: false).reason == "the tool changed nothing")
            #expect(Self.verdict(before: before, after: try Self.lint(forwarders: 1, measured: false)).reason == "a lint was not measured")
            #expect(Self.verdict(before: before, after: fewer, interface: "changed: func f() was removed").reason == "the public interface changed: func f() was removed")
            #expect(Self.verdict(before: before, after: fewer, interface: "not compared: error: no baseline").reason == "the public interface was not compared: error: no baseline")
            #expect(Self.verdict(before: before, after: fewer, state: "red").reason == "red: it fails")
            let rose = Self.verdict(before: before, after: try Self.lint(forwarders: 0, bare: 1))
            #expect(rose.reason == "a rule rose: swift-linter bare")
            #expect(rose.rose == ["swift-linter bare"])
            let same = Self.verdict(before: before, after: try Self.lint(forwarders: 3))
            #expect(same.reason == "the count did not fall")
            #expect(Self.verdict(tool: "rename", before: before, after: try Self.lint(forwarders: 3)).verdict == "kept")
            #expect(Self.verdict(tool: "conformances", before: before, after: try Self.lint(forwarders: 3)).verdict == "kept")
            let line = same.line(
                name: "a",
                sha: Git.Object.ID(rawValue: "000000000000000000000000000000000000000a"),
                tool: "fix",
                part: "p",
                before: before,
                after: before,
                state: "green",
                interface: ""
            )
            #expect(Int(line["after"]) == 3)
        }

        @Test func `the uses of old names are the lines that name one, once, with their paths in this fleet`() {
            let text = """
                /tmp/runner/work/fleet/a/Sources/A/A.swift:3:5: warning: 'f()' is deprecated: renamed to 'g()'
                /tmp/runner/work/fleet/a/Sources/A/A.swift:3:5: warning: 'f()' is deprecated: renamed to 'g()'
                /Users/x/fleet/b/Sources/B/B.swift:9:1: warning: 'T' has been renamed to 'U'
                Compiling A A.swift
                """
            #expect(
                Fleet.Sweep.Harness.uses(in: text, fleet: "/w/fleet") == [
                    "/w/fleet/a/Sources/A/A.swift:3:5: warning: 'f()' is deprecated: renamed to 'g()'",
                    "/w/fleet/b/Sources/B/B.swift:9:1: warning: 'T' has been renamed to 'U'",
                ]
            )
        }

        @Test func `a repository's errors are lowered only when each is an unused public import`() {
            let unused = """
                /w/fleet/a/Sources/A/A.swift:2:8: error: public import of 'B' was not used in public declarations or inlinable code [#UnusedImportAccess]
                /w/fleet/a/Sources/A/C.swift:1:8: error: public import of 'D' was not used in public declarations or inlinable code [#UnusedImportAccess]
                /w/fleet/b/Sources/B/B.swift:4:1: error: cannot find 'x' in scope
                """
            let places = Fleet.Sweep.Harness.imports(unusedIn: unused, of: "a")
            #expect(places?.map { "\($0.file):\($0.line)" } == ["a/Sources/A/A.swift:2", "a/Sources/A/C.swift:1"])
            #expect(Fleet.Sweep.Harness.imports(unusedIn: unused, of: "b") == nil)
            #expect(Fleet.Sweep.Harness.imports(unusedIn: unused, of: "c") == nil)
            #expect(Fleet.Sweep.Harness.lowered("import A\n    public import B\npublic import C\n", line: 2) == "import A\n    import B\npublic import C\n")
            #expect(Fleet.Sweep.Harness.lowered("import A\n", line: 1) == "import A\n")
            #expect(Fleet.Sweep.Harness.lowered("import A\n", line: 9) == "import A\n")
        }

        @Test func `the API digester's output says whether the interface is the same, changed or not compared`() {
            #expect(Fleet.Sweep.Harness.interface(exitedCleanly: true, output: "") == "same")
            #expect(
                Fleet.Sweep.Harness.interface(
                    exitedCleanly: false,
                    output: "1 breaking change detected in A:\n  💔 API breakage: func f() has been removed\n"
                ) == "changed: func f() has been removed"
            )
            #expect(Fleet.Sweep.Harness.interface(exitedCleanly: false, output: "warning: x\nerror: no such revision\n") == "not compared: error: no such revision")
        }
    }

    extension `Fleet.Sweep.Harness Tests` {
        @Test func `a kept change is pushed only while main stands at the head it was proven on`() {
            let proven = "0a1b2c3d4e5f"
            #expect(Fleet.Sweep.Harness.Push(proven: proven, patched: true, main: .success(proven)) == .due)
            #expect(
                Fleet.Sweep.Harness.Push(proven: proven, patched: true, main: .success("9f8e7d6c5b4a"))
                    == .left("main moved from 0a1b2c3 to 9f8e7d6; the change was proven on 0a1b2c3")
            )
            #expect(Fleet.Sweep.Harness.Push(proven: proven, patched: false, main: .success(proven)) == .left("its patch is missing"))
            guard case .left(let reason) = Fleet.Sweep.Harness.Push(proven: proven, patched: true, main: .failure(.repository("no such remote")))
            else {
                Issue.record("a main that cannot be read is left")
                return
            }
            #expect(reason.hasPrefix("main could not be read: "))
        }

        @Test func `the record of a push names the commit, and a change left names no commit and why`() {
            let pushed = Fleet.Sweep.Harness.Push.line(
                name: "a",
                owner: "rule-codes",
                proven: "0a",
                tool: "fix",
                commit: Git.Object.ID(rawValue: "000000000000000000000000000000000000000b"),
                reason: "pushed to main"
            )
            #expect(
                pushed.serialize() == #"{"name":"a","owner":"rule-codes","sha":"0a","tool":"fix","outcome":"pushed","commit":"000000000000000000000000000000000000000b","reason":"pushed to main"}"#
            )
            let left = Fleet.Sweep.Harness.Push.line(name: "a", owner: "rule-codes", proven: "0a", tool: "fix", commit: nil, reason: "its patch is missing")
            #expect(left.serialize() == #"{"name":"a","owner":"rule-codes","sha":"0a","tool":"fix","outcome":"left","commit":null,"reason":"its patch is missing"}"#)
        }

        @Test func `an outcome of a push has its commit, or why there is none`() throws {
            let sha = try #require(Git.Object.ID(rawValue: "000000000000000000000000000000000000000a"))
            let outcomes: [Fleet.Sweep.Harness.Push.Outcome] = [.pushed(sha), .moved("main moved"), .refused("no right")]
            #expect(outcomes.map(\.commit) == [sha, nil, nil])
            #expect(outcomes.map(\.reason) == ["pushed to main", "main moved", "no right"])
        }

        @Test func `a path is taken after the last folder of the fleet, and a line without one stays`() {
            #expect(
                Fleet.Sweep.Harness.uses(in: "/x/fleet/y/fleet/a/A.swift: 'f' is deprecated\nT has been replaced\n", fleet: "/w")
                    == ["/w/a/A.swift: 'f' is deprecated", "T has been replaced"]
            )
        }

        @Test func `an error without a place in a source file does not count as an error of the repository`() {
            let unused = "error: public import of 'B' was not used [#UnusedImportAccess]"
            let text = """
                /w/fleet/a/A.swift:2: \(unused)
                /w/fleet/a/A.txt:2:8: \(unused)
                /w/fleet/a/A.swift:x:8: \(unused)
                /w/fleet/a/A.swift:2:y: \(unused)
                /w/fleet/a/A.swift:2:8: warning: none
                /w/fleet/a/B.swift:3:8: \(unused)
                /w/fleet/a/B.swift:3:8: \(unused)
                """
            let places = Fleet.Sweep.Harness.imports(unusedIn: text, of: "a")
            #expect(places?.map { "\($0.file):\($0.line)" } == ["a/B.swift:3"])
        }

        @Test func `only the asked line is lowered, and a line before the first is none`() {
            #expect(Fleet.Sweep.Harness.lowered("public import A\n\tpublic import B", line: 2) == "public import A\n\timport B")
            #expect(Fleet.Sweep.Harness.lowered("public import A\npublic import B", line: 1) == "import A\npublic import B")
            #expect(Fleet.Sweep.Harness.lowered("public import A", line: 0) == "public import A")
            #expect(Fleet.Sweep.Harness.lowered("public import A", line: .min) == "public import A")
        }

        @Test func `a break without its line, or with an empty mark, is told as far as it is known`() {
            #expect(Fleet.Sweep.Harness.interface(exitedCleanly: false, output: "1 breaking change") == "changed: ")
            #expect(Fleet.Sweep.Harness.interface(exitedCleanly: false, output: "breaking change\nAPI breakage:none") == "changed: API breakage:none")
            #expect(Fleet.Sweep.Harness.interface(exitedCleanly: false, output: "it stopped") == "not compared: ")
        }

        @Test func `the record of a discarded change names the rules that rose, in order, and no commit where there is none`() throws {
            let before = try Self.lint(forwarders: 3)
            let after = try Self.lint(forwarders: 4, bare: 1)
            let line = Self.verdict(before: before, after: after)
                .line(name: "a", sha: nil, tool: "fix", part: "p", before: before, after: after, state: "green", interface: "same")
            #expect(Swift.String(line["sha"]) == "")
            #expect(line["rose"].serialize() == #"["swift-linter bare","swift-linter forwarder"]"#)
            let kept = Self.verdict(before: after, after: try Self.lint(forwarders: 1, bare: 1))
                .line(name: "a", sha: nil, tool: "fix", part: "p", before: after, after: try Self.lint(forwarders: 1, bare: 1), state: "green", interface: "same")
            #expect(kept["rules_before"].serialize() == #"{"swift-linter bare":1,"swift-linter forwarder":4}"#)
        }
    }
#endif
