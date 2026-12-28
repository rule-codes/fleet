#if Command && !os(Windows)
    import File_System
    import JSON
    import Fleet
    import Fleet_Fork
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.hang) struct `Fleet.Application.Fork.Oracle+run Tests` {
        typealias Judged = Fleet.Application.Stage.Judged

        static let platform = Fleet.Application.Compose.platformName

        static func broken(_ files: Swift.String...) -> Swift.String {
            files.map { "[ -e \"$PWD/\($0)\" ] && { echo \"$PWD/\($0):3:4: error: cannot find 'x' in scope\"; bad=1; }" }.joined(separator: "\n") + "\n[ -n \"$bad\" ] && exit 1"
        }

        @Test
        func `a fork that passes every test of its original has no gap`() async throws {
            let judged = try await Judged(answers: ["tests": "echo 'Working copy of https://a/b resolved at main (1)'"])
            let lines = try await judged.judge()
            #expect(try judged.gaps().isEmpty)
            #expect(lines.contains("Working copy of https://a/b resolved at main (1)"))
            #expect(lines.contains("the original's tests ran with the default traits; the counts are those with the default traits"))
            #expect(lines.contains("the original's tests: 3 listed, 3 ran, 3 passed, 0 failed, 0 skipped, 0 not measured"))
            #expect(lines.last == "rule codes fork oracle: the gaps are in \(judged.stage.root)/out.jsonl")
            let summary = try #require(lines.dropLast().last)
            #expect(summary.hasPrefix("rule codes fork oracle: rule-forks/a-m@"))
            #expect(
                summary.hasSuffix(
                    " against file://\(judged.stage.root)/m 1.0.0: 0 test files set aside in 1 builds, 3 upstream tests and 0 of the fork's own run, 0 failed, "
                        + "0 of them at the upstream's tag too, 0 gaps, 0 not listed in the README, 0 listed without a gap, 0 not read, 0 README differences not checked"
                )
            )
            #expect(try judged.runs("run-original") == 0 && judged.runs("run-fork") == 1)
        }

        @Test
        func `the command's options name its files, and without them the gaps are in the first fork's work directory`() async throws {
            let judged = try await Judged()
            let root = judged.stage.root
            let options = ["--inventory", "\(root)/inventory.json", "--comparison", "\(root)/comparison.json", "--silence", "300"]
            let ended = try await judged.stage.run(["fork", "oracle", "--work", "\(root)/work"] + options, in: "checkout")
            #expect(ended.out.hasSuffix("rule codes fork oracle: the gaps are in \(judged.work)/gaps.jsonl\n"))
            #expect(try judged.stage.exists("work/rule-forks-a-m/gaps.jsonl"))
            _ = try await judged.stage.run(["fork", "oracle", "\(root)/checkout", "--output", "\(root)/named.jsonl"] + options)
            #expect(try judged.stage.exists("named.jsonl") && judged.stage.exists("rule-fork-oracle/rule-forks-a-m"))
            let refused = try await judged.stage.run(["fork", "oracle", "\(root)/gone"] + options, exit: 2)
            #expect(refused.err.hasPrefix("rule codes fork oracle: "))
        }

        @Test
        func `a failed test is judged by census's list, then by the original here, and only what neither fails is a gap`() async throws {
            let judged = try await Judged(
                answers: ["run-fork": "failing='M_Tests.S/a() M_Tests.S/b() M_Tests.S/c()'", "run-original": "failing='M_Tests.S/b()'"],
                before: #"{"state": "red", "unpassed": [{"test": "M_Tests.S/a()", "outcome": "failed"}]}"#
            )
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["test M_Tests.S.c(): no"])
            let upstream = "test fails at file://\(judged.stage.root)/m 1.0.0 too"
            #expect(lines.contains("\(upstream) (census's list for \(Self.platform)), so it is no gap of the fork: M_Tests.S.a(): no"))
            #expect(lines.contains("\(upstream) (the original run on this machine), so it is no gap of the fork: M_Tests.S.b(): no"))
            #expect(lines.contains("test: M_Tests.S.c(): no"))
            #expect(lines.contains("  M_Tests.S.c() says: no"))
            #expect(lines.contains { $0.contains("0 of the fork's own run, 3 failed, 2 of them at the upstream's tag too, 1 gaps, 1 not listed") })
        }

        @Test
        func `a gap that the README lists is no failure, and an item without a gap is one`() async throws {
            let readme = "# M\n\n## What differs from it\n\n- test `M_Tests.S.c()`: reason\n"
            let judged = try await Judged(
                fork: ["Tests/M Tests/T.swift": "import Testing\n", "README.md": readme],
                answers: ["run": "failing='M_Tests.S/c()'; [ $side = original ] && failing="]
            )
            #expect(try await judged.judge().contains("test (listed in the README): M_Tests.S.c(): no"))
            let stale = try await Judged(fork: ["README.md": readme + "- wrong `x`: y\n- by hand\n"])
            let lines = try await stale.judge(exit: 1)
            #expect(lines.contains { $0.hasSuffix("0 gaps, 0 not listed in the README, 1 listed without a gap, 1 not read, 1 README differences not checked") })
        }

        @Test
        func `a list that census has not or that is cut short makes the original's tests run here, and one that cannot run is said`() async throws {
            let judged = try await Judged(answers: ["run": "failing='M_Tests.S/a()'"], before: #"{"state": "red", "reason": "crash", "unpassed": []}"#)
            let lines = try await judged.judge()
            #expect(lines.contains("rule codes fork oracle: census holds no complete list of the original's failing tests on \(Self.platform), so the original's tests run here"))
            #expect(try judged.gaps().isEmpty)
            let stopped = try await Judged(
                answers: ["run": "failing='M_Tests.S/a()'", "list-original": "exit 1"],
                before: Judged.green
            )
            let said = try await stopped.judge(exit: 1)
            #expect(said.contains { $0.hasPrefix("the original's tests do not run on \(Self.platform), so the fork is judged without them: ") })
            #expect(said.contains("the original's tests do not run on \(Self.platform), so the fork is judged by census's list alone"))
            let absent = try await Judged(answers: ["run": "failing='M_Tests.S/a()'", "build": "exit 0"], before: nil)
            try absent.stage.write("none", to: "comparison.json")
            let unread = try await absent.judge()
            #expect(unread.contains { $0.hasPrefix("rule codes fork oracle: ") && $0.hasSuffix("; the original's tests run here") })
        }

        @Test
        func `a test file that does not compile is set aside with each of its errors, and an error elsewhere stops the command`() async throws {
            let judged = try await Judged(
                original: ["Tests/M Tests/T.swift": "import Testing\n", "Tests/M Tests/New.swift": "x\n", "Tests/M Tests/Old.swift": "x\n"],
                fork: ["Tests/M Tests/T.swift": "import Testing\n", "Tests/M Tests/Old.swift": "ours\n"],
                answers: [
                    "tests-fork": "grep -q ours 'Tests/M Tests/Old.swift' && mended=1\n"
                        + Self.broken("Tests/M Tests/New.swift", "Tests/M Tests/Old.swift").replacing("[ -e \"$PWD/Tests/M Tests/Old", with: "[ -z \"$mended\" ] && [ -e \"$PWD/Tests/M Tests/Old"),
                    "tests-original": "grep -q ours 'Tests/M Tests/Old.swift' && exit 0\n" + Self.broken("Tests/M Tests/Old.swift"),
                ]
            )
            let lines = try await judged.judge(exit: 1)
            #expect(lines.contains("build 1: 2 errors, 2 test files set aside"))
            #expect(
                lines.contains("the original's test file does not compile at the original's own tag either, so the fork's file of that path is in its place: Tests/M Tests/Old.swift")
            )
            #expect(lines.contains("  | -x") && lines.contains("  | +ours"))
            #expect(try judged.gaps() == ["compile Tests/M Tests/New.swiftx: cannot find 'x' in scope"])
            #expect(lines.contains { $0.contains(": 1 test files set aside in 4 builds, ") })
            #expect(try judged.stage.text("work/rule-forks-a-m/original/Tests/M Tests/Old.swift") == "ours\n")
            let stopped = try await Judged(answers: ["tests": "echo \"$PWD/Sources/M/M.swift:1:2: error: no\"; exit 1"])
            #expect(
                try await stopped.judge(exit: 2).contains {
                    $0.contains("build 1 failed outside the upstream's tests: Sources/M/M.swift:1:2: error: no; see \(stopped.work)/logs/build-1.log")
                }
            )
        }

        @Test
        func `a file that compiles nowhere is a gap where the fork has none of its path, or the same one`() async throws {
            let files = ["Tests/M Tests/T.swift": "import Testing\n", "Tests/M Tests/Same.swift": "x\n"]
            let judged = try await Judged(
                original: files.merging(["Tests/M Tests/Gone.swift": "x\n"], uniquingKeysWith: { $1 }),
                fork: files,
                answers: ["tests-fork": Self.broken("Tests/M Tests/Same.swift", "Tests/M Tests/Gone.swift"), "tests-original": Self.broken("Tests/M Tests/Same.swift", "Tests/M Tests/Gone.swift")]
            )
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps().count == 2)
            #expect(!lines.contains { $0.contains("so the fork's file of that path is in its place") })
            #expect(try judged.runs("tests-fork") == 2)
        }

        @Test
        func `a compiler's error in a file that compiles in the original is a gap of its build`() async throws {
            let judged = try await Judged(
                original: ["Tests/M Tests/T.swift": "import Testing\n", "Tests/M Tests/New.swift": "x\n"],
                answers: ["tests-fork": Self.broken("Tests/M Tests/New.swift")]
            )
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["compile Tests/M Tests/New.swiftx: cannot find 'x' in scope"])
            #expect(lines.contains("compile (build 1): Tests/M Tests/New.swift:3:4: cannot find 'x' in scope"))
            #expect(lines.contains { $0.contains(": 1 test files set aside in 2 builds, ") })
        }

        @Test
        func `a build that never compiles ends after its rounds`() async throws {
            let judged = try await Judged(
                answers: ["tests": "echo \"$PWD/Tests/M Tests/T$number.swift:1:2: error: no\"; echo x > \"Tests/M Tests/T$((number + 1)).swift\"; exit 1"],
                before: Judged.green
            )
            try judged.stage.write("import Testing\n", to: "m/Tests/M Tests/T1.swift")
            _ = try await judged.stage.repository("m")
            _ = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(judged.stage.root)/m", "tag", "-f", "1.0.0"])
            #expect(try await judged.judge(exit: 2).contains { $0.contains("the tests still do not compile after 40 builds; see \(judged.work)/logs/build-*.log") })
            #expect(try judged.runs("tests-fork") == 40)
        }

        @Test
        func `an original that does not compile leaves the fork's own tests in place, and each difference is shown`() async throws {
            let judged = try await Judged(
                original: ["Tests/M Tests/T.swift": "import Testing\nlet a = 1\n", "Tests/M Tests/Gone.swift": "x\n", "Tests/M Tests/Same.swift": "x\n"],
                fork: ["Tests/M Tests/T.swift": "import Testing\nlet a = 2\n", "Tests/M Tests/Same.swift": "x\n", "Tests/Own.txt": "own\n"],
                answers: ["build-original": "echo \"$PWD/Sources/M/M.swift:1:2: error: no\"; exit 1", "run-fork": "failing='M_Tests.S/a()'"],
                before: nil
            )
            let lines = try await judged.judge(exit: 1)
            #expect(
                lines.contains(
                    "the original does not compile on \(Self.platform) (Sources/M/M.swift:1:2: error: no), so its tests are judged as the fork's own copies of them, not as the original's"
                )
            )
            #expect(lines.contains("the fork has not the original's test file Tests/M Tests/Gone.swift"))
            #expect(lines.contains("the fork's test file is not the original's: Tests/M Tests/T.swift"))
            #expect(lines.contains("  | -let a = 1") && lines.contains("  | +let a = 2"))
            #expect(!lines.contains { $0.contains("Same.swift") })
            #expect(lines.contains("the original's traits are not tried, because it does not compile here: Sources/M/M.swift:1:2: error: no"))
            #expect(try judged.gaps() == ["test M_Tests.S.a(): no"])
            #expect(try judged.runs("tests-original") == 0)
            #expect(try judged.stage.text("work/rule-forks-a-m/package/Tests/M Tests/T.swift").contains("let a = 2"))
            #expect(try judged.stage.text("work/rule-forks-a-m/package/Tests/Own.txt") == "own\n")
            for own in ["Package.swift", "Tests", "Tests/M Tests"] {
                #expect(!File(try Fleet.Application.Compose.path("\(judged.work)/package/\(own)")).stat.isSymlink)
            }
        }

        @Test
        func `an original that builds only without its pins is laid once more without them`() async throws {
            let pinned = ["Package.resolved": "{}", "Tests/M Tests/T.swift": "import Testing\n"]
            let failing = "[ -e Package.resolved ] && { touch left; echo \"$PWD/Sources/M/M.swift:1:2: error: old\"; exit 1; }"
            let judged = try await Judged(original: pinned, answers: ["build-original": failing], before: nil)
            #expect(
                try await judged.judge().contains(
                    "the original does not build with the versions its Package.resolved pins (\(judged.work)/original/Sources/M/M.swift:1:2: error: old), so it is built once more without that file"
                )
            )
            #expect(try judged.runs("build-original") == 2)
            #expect(try !judged.stage.exists("work/rule-forks-a-m/original/left"))
            let tests = try await Judged(original: pinned, answers: ["tests-original": failing, "run": "failing='M_Tests.S/a()'"], before: Judged.green)
            let lines = try await tests.judge()
            #expect(lines.contains { $0.hasPrefix("the original does not build with the versions its Package.resolved pins (") })
            #expect(try tests.runs("tests-original") == 2)
            #expect(try !tests.stage.exists("work/rule-forks-a-m/original/left"))
        }

        @Test
        func `what an earlier run left in the work folder has no part in the next`() async throws {
            let judged = try await Judged()
            for file in ["originals/old", "logs/old.log", "package/old"] { try judged.stage.write("old\n", to: "work/rule-forks-a-m/\(file)") }
            let failed = #"<testsuites><testsuite><testcase classname="M_Tests.S" name="a()"><failure message="old"></failure></testcase></testsuite></testsuites>"#
            try judged.stage.write(failed, to: "work/rule-forks-a-m/xunit.xml")
            #expect(try await judged.judge().contains("the original's tests: 3 listed, 3 ran, 3 passed, 0 failed, 0 skipped, 0 not measured"))
            #expect(try judged.runs("run-fork") == 1)
            for file in ["originals/old", "logs/old.log", "package/old"] { #expect(try !judged.stage.exists("work/rule-forks-a-m/\(file)")) }
        }

        @Test
        func `a test target with a dot in its name is renamed in each copy, and the fork's own manifest is left as it is`() async throws {
            let dotted = Judged.manifest.replacing("M Tests", with: "M.Tests")
            let files = ["Package.swift": dotted, "Tests/M.Tests/T.swift": "import Testing\n"]
            let judged = try await Judged(
                original: files,
                fork: files,
                answers: ["build-original": "echo \"$PWD/Sources/M/M.swift:1:2: error: no\"; exit 1"],
                before: nil
            )
            _ = try await judged.judge()
            for copy in ["upstream", "original", "package"] {
                #expect(try judged.stage.text("work/rule-forks-a-m/\(copy)/Package.swift") == dotted + Fleet.Fork.Oracle.Adopted.undotted)
            }
            #expect(try judged.stage.text("checkout/Package.swift") == dotted)
        }

        @Test
        func `a test that ends its process is found by halves and is a gap, and the others give their results`() async throws {
            let judged = try await Judged(answers: ["run-fork": "ending='M_Tests.S/b()'"])
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["test M_Tests.S.b(): it ends the process of the tests: Fatal error: gone"])
            #expect(lines.contains("3 tests without a result run apart"))
            #expect(lines.contains("ends the process of the tests, so it ran apart: M_Tests.S.b()"))
            #expect(lines.contains("the original's tests: 3 listed, 3 ran, 2 passed, 1 failed, 0 skipped, 0 not measured"))
        }

        @Test
        func `a run that loses tests which end well apart, or names no failure, is a gap of the run`() async throws {
            let judged = try await Judged(answers: ["run-fork": "[ -z \"$filters\" ] && { echo 'Fatal error: gone'; exit 132; }"])
            _ = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["run : the run lost tests that end well when they run apart: Fatal error: gone"])
            let odd = try await Judged(answers: ["run-fork": "(tests); exit 3"])
            _ = try await odd.judge(exit: 1)
            #expect(try odd.gaps() == ["run : swift test ended exited(code: 3) and reported no failed test"])
            let unlisted = try await Judged(answers: ["list-fork": "exit 1"])
            #expect(try await unlisted.judge(exit: 2).contains { $0.contains("swift test list ended exited(code: 1); see \(unlisted.work)/logs/test-list.log") })
        }
    }
#endif
