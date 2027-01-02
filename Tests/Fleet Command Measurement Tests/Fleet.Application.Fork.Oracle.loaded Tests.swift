#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Fork.Oracle.loaded Tests` {
        typealias Judged = Fleet.Application.Stage.Judged

        static func beside(_ tests: Swift.String, on side: Swift.String, runs: Swift.String = "*") -> Swift.String {
            "[ -z \"$filters\" ] && case \"$side $number\" in \"\(side) \"\(runs)) failing='\(tests)' ;; esac"
        }

        @Test
        func `a test that fails beside the others and passes alone is no gap where the original's fails so too`() async throws {
            let judged = try await Judged(
                answers: ["run": Self.beside("M_Tests.S/a()", on: "fork") + "\n" + Self.beside("M_Tests.S/a()", on: "original", runs: "3")]
            )
            let lines = try await judged.judge()
            #expect(lines.contains("test fails beside the other tests in the original too, and passes alone, so it is no gap: M_Tests.S/a()"))
            #expect(try judged.runs("run-original") == 3 && judged.runs("run-fork") == 1)
        }

        @Test
        func `one that the original never fails so runs again in the fork's suite, and is a gap when it fails again`() async throws {
            let judged = try await Judged(answers: ["run": Self.beside("M_Tests.S/a()", on: "fork")])
            let lines = try await judged.judge(more: 2, exit: 1)
            #expect(try judged.gaps() == ["test M_Tests.S.a(): no"])
            #expect(
                lines.contains(
                    "test fails beside the other tests again, so it is a gap though it passes alone: M_Tests.S/a(): the fork failed 2 of 2 runs, the original 0 of 5"
                )
            )
            #expect(lines.count { $0 == "  M_Tests.S.a() says: no" } == 2)
            #expect(try judged.runs("run-original") == 5 && judged.runs("run-fork") == 2)
            let once = try await Judged(answers: ["run": Self.beside("M_Tests.S/a()", on: "fork", runs: "1")])
            #expect(
                try await once.judge().contains(
                    "test failed beside the other tests once, and never again: M_Tests.S/a(): the fork failed 1 of 4 runs, the original 0 of 3"
                )
            )
            #expect(try once.runs("run-fork") == 4)
        }

        @Test
        func `one that the original fails only in a later run is no gap, and the counts of both are said`() async throws {
            let judged = try await Judged(
                answers: ["run": Self.beside("M_Tests.S/a()", on: "fork") + "\n" + Self.beside("M_Tests.S/a()", on: "original", runs: "4")]
            )
            let lines = try await judged.judge(more: 5)
            #expect(
                lines.contains(
                    "test fails beside the other tests in the original too, and passes alone, so it is no gap: M_Tests.S/a(): the fork failed 2 of 2 runs, the original 1 of 4"
                )
            )
            #expect(try judged.runs("run-original") == 4)
        }

        @Test
        func `where the time for more runs of the original is spent, the gap says so`() async throws {
            let judged = try await Judged(answers: ["run": Self.beside("M_Tests.S/a()", on: "fork")])
            #expect(
                try await judged.judge(more: 9, limit: 0, exit: 1).contains(
                    "test fails beside the other tests again, so it is a gap though it passes alone: M_Tests.S/a(): the fork failed 2 of 2 runs, "
                        + "the original 0 of 3, where the time limit ended the runs of the original"
                )
            )
            #expect(try judged.runs("run-original") == 3)
        }

        @Test
        func `a later run of the original that cannot be read ends its runs, and one of the fork stops the command`() async throws {
            let lost = "[ -z \"$filters\" ] && [ $side = original ] && [ \"$number\" = 2 ] && rm -f \"${events%.events}\""
            let judged = try await Judged(answers: ["run": Self.beside("M_Tests.S/a()", on: "fork") + "\n" + lost])
            #expect(try await judged.judge(exit: 1).contains { $0.hasPrefix("the original's tests do not run on ") && $0.contains("/logs/original-2.log") })
            #expect(try judged.runs("run-original") == 2)
            let together = "[ -z \"$filters\" ] && [ $side = fork ] && failing='M_Tests.S/a() M_Tests.S/b()'; case \"$events\" in */together-*) rm -f \"${events%.events}\" ;; esac"
            #expect(try await Judged(answers: ["run": together]).judge(exit: 2).contains { $0.contains("/logs/together-original-1-") })
        }

        @Test
        func `tests that the original never fails together are gaps, and the fork does not run them so`() async throws {
            let judged = try await Judged(answers: ["run": Self.beside("M_Tests.S/a() M_Tests.S/b()", on: "fork")])
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["test M_Tests.S.a(): no", "test M_Tests.S.b(): no"])
            #expect(lines.count { $0.hasSuffix(", and 0 of 10 rounds beside the other failed tests") } == 2)
            #expect(try judged.stage.calls.count { $0.contains(" --ignore-lock ") } == 20)
        }

        @Test
        func `the original's whole run that showed a failure is its first run beside the others too`() async throws {
            let judged = try await Judged(answers: ["run": "failing='M_Tests.S/a()'\n" + Self.beside("M_Tests.S/a() M_Tests.S/b()", on: "fork")])
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["test M_Tests.S.b(): no"])
            #expect(lines.contains { $0.contains("M_Tests.S/b(): the fork failed 2 of 2 runs, the original 0 of 3") })
            #expect(try judged.runs("run-original") == 3)
        }

        @Test
        func `a test that ends well alone and gives no result has not passed`() async throws {
            let judged = try await Judged(answers: ["run-fork": "failing='M_Tests.S/a()'; [ -n \"$filters\" ] && exit 0"])
            _ = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["test M_Tests.S.a(): no"])
        }

        @Test
        func `a test that fails alone too is a gap where the original's tests cannot be built`() async throws {
            let judged = try await Judged(answers: ["run-fork": "failing='M_Tests.S/a()'", "tests-original": "exit 1"])
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["test M_Tests.S.a(): no"])
            #expect(lines.contains("the original's tests do not run on \(Fleet.Application.Compose.platformName), so the fork is judged by census's list alone"))
        }

        @Test
        func `tests that fail together run together, each in its own process, on the original and then as often on the fork`() async throws {
            let together = """
                [ -z "$filters" ] && [ $side = fork ] && failing='M_Tests.S/a() M_Tests.S/b()'
                case "$events" in */together-original-2-*) selected 'M_Tests.S/a()' && failing='M_Tests.S/a()' ;; */together-fork-*) failing='M_Tests.S/a()' ;; esac
                """
            let judged = try await Judged(answers: ["run": together])
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["test M_Tests.S.b(): no"])
            #expect(
                lines.contains(
                    "test fails beside the other failed tests in the original too, each in its own process, so it is no gap: "
                        + "M_Tests.S/a(): the original failed 1 of 10 rounds together, the fork 10 of 10"
                )
            )
            #expect(lines.contains { $0.hasPrefix("test fails beside the other tests again, ") && $0.hasSuffix(", and 0 of 10 rounds beside the other failed tests") })
            #expect(try judged.stage.calls.count { $0.contains(" --ignore-lock ") } == 40)
            #expect(try judged.stage.exists("work/rule-forks-a-m/logs/together-fork-10-2.log"))
        }

        @Test
        func `a performance test whose times alone spread runs alone until it passes, and no more than three times`() async throws {
            let spread = """
                said() { echo "/w/T.swift:1: error: M_Tests.S.a : failed: The relative standard deviation of the measurements is 10.1% which is higher than the max allowed of 10.0%."; }
                case "$side ${xunit##*/}" in
                    "fork xunit.xml" | "fork alone-1-1.xml") said; failing='M_Tests.S/a' ;;
                esac
                """
            let judged = try await Judged(["M_Tests.S/a", "M_Tests.S/b()"], answers: ["run": spread])
            let lines = try await judged.judge()
            #expect(lines.contains("test failed for the spread of its times alone, and passed when run by itself: M_Tests.S/a"))
            #expect(try judged.stage.exists("work/rule-forks-a-m/logs/alone-1-2.log"))
            #expect(try !judged.stage.exists("work/rule-forks-a-m/logs/alone-1-3.log"))
            #expect(try judged.runs("run-original") == 0)
        }

        @Test(arguments: [
            ("apart", "[ -z \"$filters\" ] && { echo 'Fatal error: gone'; exit 132; }; failing='M_Tests.S/a()'"), ("alone", "failing='M_Tests.S/a()'"),
            ("again", beside("M_Tests.S/a()", on: "fork")),
        ])
        func `what a test writes when it runs apart, alone or again is shown with its failure`(run: Swift.String, answer: Swift.String) async throws {
            let error = "/w/T.swift:1: error: M_Tests.S.a() : it broke \(run)"
            let judged = try await Judged(answers: ["run-fork": "\(answer)\ncase \"$events\" in */\(run)-*) selected 'M_Tests.S/a()' && echo '\(error)' ;; esac"])
            #expect(try await judged.judge(exit: 1).contains("  M_Tests.S.a() says: \(error)"))
        }

        @Test
        func `a test that in the original fails for the spread of its times alone, beside the other failed tests, is a gap`() async throws {
            let spread = "The relative standard deviation of the measurements is 10.1% which is higher than the max allowed of 10.0%."
            let answer = """
                case "$events" in */together-original-*)
                    selected 'M_Tests.S/a' && { echo "/w/T.swift:1: error: M_Tests.S.a : failed: \(spread)"; failing='M_Tests.S/a'; } ;;
                esac
                """
            let judged = try await Judged(["M_Tests.S/a", "M_Tests.S/b()"], answers: ["run": Self.beside("M_Tests.S/a M_Tests.S/b()", on: "fork") + "\n" + answer])
            _ = try await judged.judge(exit: 1)
            #expect(try judged.gaps().count == 2)
        }

        @Test
        func `more than fifty failed tests do not run alone`() async throws {
            let tests = (0..<51).map { "M_Tests.S/t\($0)()" }
            let judged = try await Judged(tests, answers: ["run": "failing='\(tests.joined(separator: " "))'"])
            _ = try await judged.judge()
            #expect(try !judged.stage.exists("work/rule-forks-a-m/logs/alone-1-1.log"))
            let fewer = try await Judged(Swift.Array(tests.dropLast()), answers: ["run-fork": "[ \"$number\" = 1 ] && [ -z \"$filters\" ] && failing='\(tests.joined(separator: " "))'"])
            try fewer.stage.write("exit 1\n", to: "answers/tests-original")
            _ = try await fewer.judge()
            #expect(try fewer.stage.exists("work/rule-forks-a-m/logs/alone-50-1.log"))
        }

        static let endless = "[ -z \"$serial\" ] && [ -z \"$filters\" ] && { begin 'M_Tests.S/a()'; begin 'M_Tests.S/b()'; sleep 36000; }"

        @Test
        func `tests that hang only beside each other are a gap where the original's do not, and none where they do`() async throws {
            let fork = try await Judged(answers: ["run-fork": Self.endless])
            let lines = try await fork.judge(silence: 50, exit: 1)
            #expect(try fork.gaps() == ["run : these tests hang beside each other, where the original's do not: M_Tests.S/a(), M_Tests.S/b()"])
            #expect(lines.contains("rule codes fork oracle: the Swift Testing half hung, so it runs once more one test at a time"))
            #expect(
                lines.contains("the Swift Testing half ran one test at a time, because with its tests beside each other these hung: M_Tests.S/a(), M_Tests.S/b()")
            )
            #expect(try fork.runs("run-original") == 3)
            #expect(try fork.stage.exists("work/rule-forks-a-m/logs/test.log-serial"))
            #expect(try fork.stage.calls.contains { $0.contains("/xunit-serial.xml ") && $0.hasSuffix(" --disable-xctest --no-parallel") })
            let both = try await Judged(answers: ["run": Self.endless])
            #expect(try await both.judge(silence: 50).contains("the original's Swift Testing tests hang beside each other too, so it is no gap of the fork"))
        }

        static func hanging(after report: Swift.String) -> Swift.String {
            "[ -z \"$serial$filters\" ] && { echo '\(report)' > \"$xunit\"; begin 'M_Tests.S/a()'; sleep 36000; }"
        }

        @Test
        func `the report XCTest finished before the other half hung counts, and one cut short does not`() async throws {
            let tests = ["M_Tests.S/a()", "M_Tests.X/testA"]
            let passed = "<testsuites><testsuite><testcase classname=\"M_Tests.X\" name=\"testA\"></testcase>"
            let whole = try await Judged(tests, answers: ["run": Self.hanging(after: passed + "</testsuite></testsuites>")])
            #expect(try await !whole.judge(silence: 50).contains { $0.hasSuffix(" tests without a result run apart") })
            let cut = try await Judged(
                tests,
                answers: ["run": Self.hanging(after: passed), "run-fork": Self.hanging(after: passed) + "\n[ -n \"$serial\" ] && { pass 'M_Tests.S/a()'; close; exit 0; }"]
            )
            #expect(try await cut.judge(silence: 50, exit: 1).contains("1 tests without a result run apart"))
            #expect(try cut.gaps().count == 1)
            #expect(try cut.gaps().allSatisfy { $0.hasPrefix("run : the run lost tests that end well when they run apart: ") })
        }

        @Test
        func `a test that XCTest skips counts as skipped`() async throws {
            let report = "<testsuites><testsuite><testcase classname=\"M_Tests.X\" name=\"testA\"></testcase></testsuite></testsuites>"
            let judged = try await Judged(
                ["M_Tests.S/a()", "M_Tests.X/testA"],
                answers: ["run": "echo '\(report)' > \"$xunit\"; echo \"Test Case 'M_Tests.X.testA' skipped (0.1 seconds)\"; pass 'M_Tests.S/a()'; close; exit 0"]
            )
            #expect(try await judged.judge().contains("the original's tests: 2 listed, 2 ran, 1 passed, 0 failed, 1 skipped, 0 not measured"))
        }

        @Test
        func `where the original cannot be asked, or the hanging tests cannot be told, a hang beside each other is a gap`() async throws {
            let judged = try await Judged(
                answers: [
                    "run-fork": "[ -z \"$serial$filters\" ] && { echo '◇ Test a() started.'; echo '✔ Test a() passed after 0.1 seconds.'; sleep 36000; }", "tests-original": "exit 1",
                ]
            )
            let lines = try await judged.judge(silence: 50, exit: 1)
            #expect(try judged.gaps() == ["run : these tests hang beside each other, where the original's do not: tests that cannot be told"])
            #expect(lines.contains { $0.hasPrefix("the original's tests do not run on ") })
            #expect(try judged.runs("run-original") == 0)
        }

        @Test
        func `a test that hangs by itself too is named by the gap of the run`() async throws {
            let judged = try await Judged(answers: ["run-fork": "begin 'M_Tests.S/a()'; sleep 36000"])
            let lines = try await judged.judge(silence: 50, exit: 1)
            let gap = "the oracle ended `swift test` at its time limit (no output for 50 s), so this is no crash of the tests; started and not ended: M_Tests.S/a()"
            #expect(try judged.gaps() == ["run : \(gap)"])
            #expect(lines.contains("rule codes fork oracle: \(gap)"))
        }
    }
#endif
