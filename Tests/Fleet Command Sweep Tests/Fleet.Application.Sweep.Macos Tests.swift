#if Command
    import File_System
    import Fleet
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Macos {
        @Suite(.instance) struct Test {
            @Test(.hang)
            func `fork-surface compares the checkouts as cloned, then lints copies, and exits with the comparison`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-macos-tests", key: "", suffix: "")
                let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-macos-tests-"))
                defer { Fleet.Application.Sweep.remove("\(root)") }
                for (surface, lint) in [(Swift.Int32(0), Swift.Int32(1)), (1, 0)] {
                    var log = Fleet.Application.Sweep.Macos.Log(work: "\(root)")
                    var ran: [(program: [Swift.String], directory: Swift.String?)] = []
                    let code = try await Fleet.Application.Sweep.Macos.surface(
                        of: [("rule-forks/a@main", "/src/a"), ("rule-forks/b", "/src/b")],
                        rule: "rule",
                        work: "\(root)",
                        found: "\(root)",
                        &log
                    ) { program, directory in
                        ran.append((program, directory))
                        if program.contains("surface") { return (surface, "", "") }
                        return (program.contains("lint") ? lint : 0, "", "")
                    }

                    #expect(code == surface)
                    let compared = try #require(ran.firstIndex { $0.program.contains("surface") })
                    #expect(ran[compared].program.suffix(2) == ["/src/a", "/src/b"])
                    let linted = ran.indices.filter { ran[$0].program.contains("--fix") }
                    #expect(linted.count == 2)
                    #expect(linted.allSatisfy { $0 > compared })
                    #expect(linted.compactMap { ran[$0].directory } == ["\(root)/lint/a", "\(root)/lint/b"])
                    #expect(log.text.contains("lint --fix on rule-forks/a@main: exit \(lint)"))
                }
            }

            @Test
            func `the repositories of only are the words that are owner and name`() {
                #expect(Fleet.Application.Sweep.Macos.repositories("rule-codes/postgresql@main --traits PostgresNIO a/b") == ["rule-codes/postgresql", "a/b"])
            }

            @Test
            func `pkg builds every trait unless its arguments name traits`() {
                #expect(Fleet.Application.Sweep.Macos.test("a/b@v1").arguments == ["--enable-all-traits"])
                #expect(Fleet.Application.Sweep.Macos.test("rule-forks/b@v1").arguments == [])
                let named = Fleet.Application.Sweep.Macos.test("a/b --traits X --filter Y")
                #expect(named.value == "a/b")
                #expect(named.arguments == ["--traits", "X", "--filter", "Y"])
            }

            @Test
            func `repeat is taken out of the arguments for swift test`() {
                let repeated = Fleet.Application.Sweep.Macos.test("a/b@v1 --repeat 20")
                #expect(repeated.runs == 20)
                #expect(repeated.arguments == ["--enable-all-traits"])
                #expect(Fleet.Application.Sweep.Macos.test("a/b").runs == 1)
            }

            @Test
            func `the tally names each failed test with the runs it failed in`() {
                let xctest = "Test Case '-[T.A testNow]' failed (0.001 seconds)."
                let swift = "✘ Test \"a sleep\" failed after 0.1 seconds with 1 issue.\n✘ Test run with 2 tests in 1 suite failed after 0.1 seconds with 1 issue."
                #expect(
                    Fleet.Application.Sweep.Macos.tally([(1, xctest), (0, ""), (1, xctest + "\n" + swift)]) == [
                        "repeat: 2 of 3 runs failed",
                        "repeat: failed in 1 of 3 runs: \"a sleep\"",
                        "repeat: failed in 2 of 3 runs: -[T.A testNow]",
                    ]
                )
            }

            @Test
            func `a ref is a branch or tag by name, else a commit of 7 to 40 hex digits`() {
                #expect(Fleet.Application.Sweep.Macos.reference("a/b", named: { _ in false }).reference == .main)
                #expect(Fleet.Application.Sweep.Macos.reference("a/b@main", named: { _ in false }).reference == .named("main"))
                #expect(Fleet.Application.Sweep.Macos.reference("a/b@abc1234", named: { _ in false }).reference == .commit("abc1234"))
                #expect(Fleet.Application.Sweep.Macos.reference("a/b@abc1234", named: { _ in true }).reference == .named("abc1234"))
                #expect(Fleet.Application.Sweep.Macos.reference("a/b@", named: { _ in false }).refused == "no ref after @")
                #expect(Fleet.Application.Sweep.Macos.reference("ab", named: { _ in false }).refused == "not owner/repo")
                #expect(Fleet.Application.Sweep.Macos.reference("a/b@x..y", named: { _ in false }).reference == nil)
            }

            @Test
            func `the summary keeps the marked lines, the failed expectations and the error lines`() {
                let log = """
                    rule-codes/byte abc1234
                    noise
                    /w/src/byte/Sources/A.swift:3:4: error: cannot find 'x' in scope
                    Test run with 12 tests in 3 suites failed after 1.0 seconds with 1 issue.
                    Expectation recorded an issue at A.swift:9
                      first
                    """
                let summary = Fleet.Application.Sweep.Macos.summary(of: log)
                #expect(summary.contains("rule-codes/byte abc1234\n"))
                #expect(summary.contains("Test run with 12 tests"))
                #expect(!summary.contains("noise"))
                #expect(summary.contains("----- failed expectations -----\nExpectation recorded an issue at A.swift:9\n  first\n"))
                #expect(summary.hasSuffix("----- error lines -----\n/w/src/byte/Sources/A.swift:3:4: error: cannot find 'x' in scope\n"))
                #expect(Fleet.Application.Sweep.Macos.errors(of: log, under: "/w/src") == ["byte/Sources/A.swift:3:4: error: cannot find 'x' in scope"])
                #expect(Fleet.Application.Sweep.Macos.counts(of: log) == ["error lines: 1", "Test run with 12 tests"])
            }

            @Test
            func `a run takes the newest earlier result with exactly its inputs, and none when an input differs`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-macos-tests", key: "", suffix: "")
                let results = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-macos-"))"
                defer { Fleet.Application.Sweep.remove(results) }
                for (run, status, inputs) in [("9", 1, "commit a"), ("10", 0, "commit a"), ("11", 1, "commit b")] {
                    try Fleet.Application.Compose.make("\(results)/\(run)")
                    try Fleet.Application.Compose.write(inputs, at: "\(results)/\(run)/inputs.txt")
                    try Fleet.Application.Compose.write("===== SUMMARY (pkg a/b, exit \(status)) =====\n", at: "\(results)/\(run)/summary.txt")
                }
                let found = try Fleet.Application.Sweep.Macos.earlier("commit a", beside: "\(results)/12")
                #expect(found?.run == "results/10")
                #expect(found?.status == 0)
                #expect(try Fleet.Application.Sweep.Macos.earlier("commit b", beside: "\(results)/12")?.status == 1)
                #expect(try Fleet.Application.Sweep.Macos.earlier("commit c", beside: "\(results)/12") == nil)
            }

            @Test(arguments: [
                ("a", false), ("a/b", true), ("a/b/c", false), ("a/", false), ("/b", false), ("a/b c", false), ("a/b_c.d-e9", true), ("a/é", false), ("a/b!", false),
            ])
            func `a repository is an owner and a name of plain letters, digits and three signs`(text: Swift.String, isNamed: Swift.Bool) {
                #expect(Fleet.Application.Sweep.Macos.named(text) == isNamed)
            }

            @Test(arguments: [
                ("a/b --repeat 0", ["--enable-all-traits", "--repeat", "0"], 1),
                ("a/b --repeat", ["--enable-all-traits", "--repeat"], 1),
                ("a/b --repeat x", ["--enable-all-traits", "--repeat", "x"], 1),
                ("a/b --filter A --repeat 3 B", ["--enable-all-traits", "--filter", "A", "B"], 3),
                ("", ["--enable-all-traits"], 1),
            ])
            func `only a count of runs above zero is taken out of the arguments`(only: Swift.String, arguments: [Swift.String], runs: Swift.Int) {
                let test = Fleet.Application.Sweep.Macos.test(only)
                #expect(test.arguments == arguments)
                #expect(test.runs == runs)
            }

            @Test
            func `a run is one whose output says that tests ran`() {
                #expect(Fleet.Application.Sweep.Macos.ran("Test run with 1 test"))
                #expect(Fleet.Application.Sweep.Macos.ran("Executed 1 test"))
                #expect(!Fleet.Application.Sweep.Macos.ran("error: no such module"))
            }

            @Test
            func `the failed tests are those of XCTest and of Swift Testing, by an issue or a failure`() {
                let log = """
                    Test Case 'A.a' passed (0.1 seconds).
                    Test Case 'A.b' failed (0.1 seconds).
                    ✘ Test c() recorded an issue at A.swift:1:1: no
                    􀢄 Test "d e" failed after 0.1 seconds with 1 issue.
                    ✘ Test f() skipped
                    ✘ Suite G failed after 0.1 seconds.
                    ✘ Test run with 3 tests in 1 suite failed after 0.1 seconds.
                    ✔ Test h() failed after 0.1 seconds
                    """
                #expect(Fleet.Application.Sweep.Macos.failed(of: log) == ["A.b", "c()", "\"d e\""])
            }

            @Test(arguments: [
                ("abcdef", Fleet.Application.Sweep.Macos.Reference.named("abcdef")), ("abcdef0", .commit("abcdef0")), ("abcdefg", .named("abcdefg")),
                (Swift.String(repeating: "a", count: 40), .commit(Swift.String(repeating: "a", count: 40))), (Swift.String(repeating: "a", count: 41), .named(Swift.String(repeating: "a", count: 41))),
                ("v1", .named("v1")), ("-v1", nil), ("a b", nil), ("a\tb", nil), ("a~1", nil), ("a..b", nil), ("a^", nil), ("a:b", nil), ("a?", nil), ("a*", nil), ("a[", nil), ("a\\b", nil),
            ])
            func `a ref is refused where git takes no such name`(ref: Swift.String, reference: Fleet.Application.Sweep.Macos.Reference?) {
                let decided = Fleet.Application.Sweep.Macos.reference("a/b@\(ref)", named: { _ in false })
                #expect(decided.repository == "a/b")
                #expect(decided.reference == reference)
                #expect(decided.refused == (reference == nil ? "'\(ref)' is neither a branch, a tag nor a commit of 7 to 40 hex digits" : nil))
            }

            @Test(arguments: [
                "repeat: 1 of 2 runs failed", "error: x not found", "a: error: could not y", "error: failed to z", "Test run with 1 test", "lint --fix on a/b: exit 0", "clone failed: a/b",
                "  fatal: no", "rule codes ci source exit 1", "rule codes fork surface exit 0", "Executed 12 tests, with 0 failures", "a/b abc1234", "✘ Test a() failed", "✘ Test a() failed after 1 s",
                "􀢄 Test a() recorded an issue",
            ])
            func `a line that says how the run went is marked`(line: Swift.String) {
                #expect(Fleet.Application.Sweep.Macos.marks(line))
            }

            @Test(arguments: [
                "error: x", "not found", " repeat: 1", "Executed tests", "Executed 12 files", "a/b abcXYZ", "a/b ABC1234", "ab abc1234", "a/b abc1234 x", "a/b ", "✘ Suite A failed",
                "✔ Test a() failed", "✘ Test a() started",
                " fatal: no", "clone failed", "",
            ])
            func `any other line is not marked`(line: Swift.String) {
                #expect(!Fleet.Application.Sweep.Macos.marks(line))
            }

            @Test(arguments: [
                ("error: a", true), ("a.swift:1:2: error: a", true), ("[1;31merror: a", false), ("terror: a", false), ("terror: error: a", true), ("error : a", false), ("Xerror: a", true),
                ("no error", false), ("1error: a", true),
            ])
            func `an error line has the word error, not the end of a longer one`(line: Swift.String, isError: Swift.Bool) {
                #expect(Fleet.Application.Sweep.Macos.error(line) == isError)
            }

            @Test
            func `the summary holds at most 30 marked lines, 60 lines of failed expectations and the last 15 errors, each cut`() {
                let marked = (10...50).map { "repeat: \($0)" }
                let issues = (10...30).map { "\($0) recorded an issue \(Swift.String(repeating: "x", count: 500))\n1\n2\n3\n4\n5" }
                let errors = (10...30).map { "error: \($0) \(Swift.String(repeating: "y", count: 400))" }
                let parts = Fleet.Application.Sweep.Macos.summary(of: (marked + marked + issues + errors).joined(separator: "\n")).split(separator: "-----").map { $0.split(separator: "\n") }
                #expect(parts.count == 5)
                #expect(parts[0].map(Swift.String.init) == Swift.Array(marked.prefix(30)))
                #expect(parts[2].count == 60)
                #expect(parts[2].first?.count == 400)
                #expect(parts[2][1...4] == ["1", "2", "3", "4"] && parts[2][5].hasPrefix("11 recorded"))
                #expect(parts[4].map { $0.prefix(9) } == (16...30).map { "error: \($0)" })
                #expect(parts[4].first?.count == 300)
            }

            @Test
            func `the errors of a build are its places with a line and a column, each once, without the checkouts' folder`() {
                let log = """
                    /w/src/a/B.swift:3:4: error: b
                    /w/src/a/B.swift:3:4: error: b
                    /w/source/A.swift:1:2: error: a
                    a/B.swift:3:4: error: relative
                    /w/src/a/B.swift:3: error: no column
                    /w/src/a/B.swift:x:4: error: no line
                    /w/src/a/B.swift::4: error: empty
                    /w/src/a/B.swift:3:4: warning: w
                    """
                #expect(Fleet.Application.Sweep.Macos.errors(of: log, under: "/w/src") == ["/w/source/A.swift:1:2: error: a", "a/B.swift:3:4: error: b"])
            }

            @Test
            func `the counts are those of the lines that end a run, five at most`() {
                let lines = ["error: x", "Test run with 12 tests in", "Test run with 12 tests in", "Executed 3 tests, with", "Executed tests", "Test run with 4 suites"]
                #expect(Fleet.Application.Sweep.Macos.counts(of: lines.joined(separator: "\n")) == ["error lines: 1", "Executed 3 tests", "Test run with 12 tests"])
                #expect(Fleet.Application.Sweep.Macos.counts(of: (1...9).map { "Executed \($0) tests" }.joined(separator: "\n")).count == 6)
            }

            @Test
            func `an earlier result needs its inputs, a summary with a status, and a folder beside the new one`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-macos-tests", key: "", suffix: "")
                let results = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-macos-"))"
                defer { Fleet.Application.Sweep.remove(results) }
                #expect(try Fleet.Application.Sweep.Macos.earlier("a", beside: "results") == nil)
                #expect(try Fleet.Application.Sweep.Macos.earlier("a", beside: "\(results)/2") == nil)
                for (run, summary) in [("9", nil), ("8", "no status"), ("7", "S (pkg, exit x)"), ("early", "S (pkg, exit 4)"), ("3", "S (pkg, exit 3)")] {
                    try Fleet.Application.Compose.make("\(results)/\(run)")
                    try Fleet.Application.Compose.write("a", at: "\(results)/\(run)/inputs.txt")
                    if let summary { try Fleet.Application.Compose.write(summary, at: "\(results)/\(run)/summary.txt") }
                }
                try Fleet.Application.Compose.make("\(results)/10")
                try Fleet.Application.Compose.write("S (pkg, exit 5)", at: "\(results)/10/summary.txt")
                let found = try Fleet.Application.Sweep.Macos.earlier("a", beside: "\(results)/2")
                #expect(found?.run == "results/3")
                #expect(found?.status == 3)
                #expect(found?.summary == "S (pkg, exit 3)")
            }

            @Test(.hang)
            func `a fork that cannot be copied is not linted, and one whose output cannot be kept says so`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-macos-tests", key: "", suffix: "")
                let root = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-macos-tests-"))"
                defer { Fleet.Application.Sweep.remove(root) }
                try Fleet.Application.Compose.make("\(root)/lint-b.txt")
                var log = Fleet.Application.Sweep.Macos.Log(work: root)
                _ = try await Fleet.Application.Sweep.Macos.surface(of: [("o/a", "/src/a"), ("o/b", "/src/b")], rule: "rule", work: root, found: root, &log) { program, _ in
                    program.contains("/src/a") && program.contains("-R") ? (1, "", "no room") : (0, program.contains("status") ? " M a\n M b\n" : "out", "err")
                }
                #expect(
                    log.text.hasPrefix(
                        "lint --fix on o/a: not run, the checkout could not be copied: no room\nouterr\nrule codes fork surface exit 0\nlint --fix on o/b: exit 0, 2 files changed in a copy\n"
                    )
                )
                #expect(log.text.contains("lint --fix on o/b: its output was not kept: "))
                #expect(try Fleet.Composition.text(at: Fleet.Application.Compose.path("\(root)/surface.txt")) == "outerr")
            }

            @Test(.hang)
            func `a program that cannot start, or in a folder that is none, gives no status`() async {
                let absent = await Fleet.Application.Sweep.Macos.spawn(["/no/such/program"])
                #expect(absent.code == -1 && absent.out.isEmpty && absent.err.contains("cannot run /no/such/program"))
                #expect(await Fleet.Application.Sweep.Macos.spawn(["/usr/bin/env", "true"], in: "").code == -1)
                let ended = await Fleet.Application.Sweep.Macos.spawn(["/usr/bin/env", "sh", "-c", "echo a; echo b >&2; exit 3"], in: "/")
                #expect(ended.code == 3 && ended.out == "a\n" && ended.err == "b\n")
                #expect(await Fleet.Application.Sweep.Macos.spawn(["/usr/bin/env", "sh", "-c", "kill -9 $$"]).code == -1)
                #expect(await Fleet.Application.Sweep.Macos.spawn([]).code == -1)
            }
        }
    }
#endif
