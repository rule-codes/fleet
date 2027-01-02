#if Command
    import Fleet
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Sweep

    @Suite(.instance) struct `Fleet.Sweep.Unpassed Tests` {
        typealias Unpassed = Fleet.Sweep.Unpassed
        typealias Test = Sweep::Sweep.Unpassed

        static let listed = ["XTTests.ATests/testFail", "XTTests.ATests/testSkip", "XTTests.ATests/testSkipBare", "XTTests.BTests/off()"]

        @Test func `a log of XCTest on Linux names each failed and skipped test under its module, with its reason`() {
            let log = """
                Test Case 'ATests.testFail' started at 2026-12-24 18:36:52.309
                /w/fleet/xt/Tests/XTTests/a.swift:4: error: ATests.testFail : XCTAssertEqual failed: ("1") is not equal to ("2") - why : so
                /w/fleet/xt/Tests/XTTests/a.swift:5: error: ATests.testFail : a second
                Test Case 'ATests.testFail' failed (0.002 seconds)
                Test Case 'ATests.testPass' started at 2026-12-24 18:36:52.311
                Test Case 'ATests.testPass' passed (0.0 seconds)
                Test Case 'ATests.testSkip' started at 2026-12-24 18:36:52.311
                /w/fleet/xt/Tests/XTTests/a.swift:6: ATests.testSkip : Test skipped - no device
                Test Case 'ATests.testSkip' skipped (0.0 seconds)
                Test Case 'ATests.testSkipBare' started at 2026-12-24 18:36:52.312
                /w/fleet/xt/Tests/XTTests/a.swift:7: ATests.testSkipBare : Test skipped
                Test Case 'ATests.testSkipBare' skipped (0.0 seconds)
                """
            #expect(
                Unpassed.tests(log: log, listed: Self.listed) == [
                    Test(test: "XTTests.ATests/testFail", outcome: .failed, reason: "XCTAssertEqual failed: (\"1\") is not equal to (\"2\") - why : so"),
                    Test(test: "XTTests.ATests/testSkip", outcome: .skipped, reason: "no device"),
                    Test(test: "XTTests.ATests/testSkipBare", outcome: .skipped),
                ]
            )
        }

        @Test func `a log of XCTest on macOS names the test alike, and one that had not ended when the run trapped failed`() {
            let log = """
                Test Case '-[XTTests.ATests testFail]' started.
                /w/fleet/xt/Tests/XTTests/a.swift:4: error: -[XTTests.ATests testFail] : failed - no file
                Test Case '-[XTTests.ATests testFail]' failed (0.132 seconds).
                Test Case '-[XTTests.ATests testSkip]' started.
                XTTests/a.swift:9: Fatal error: Index out of range
                """
            #expect(
                Unpassed.tests(log: log) == [
                    Test(test: "XTTests.ATests/testFail", outcome: .failed, reason: "failed - no file"),
                    Test(test: "XTTests.ATests/testSkip", outcome: .failed, reason: "XTTests/a.swift:9: Fatal error: Index out of range"),
                ]
            )
        }

        @Test func `a report of Swift Testing names each failed and skipped test once, with its reason`() {
            let report = """
                <testcase classname="XTTests.BTests" name="named()" time="0.1" >
                  <failure message="Expectation failed: 1 == 2 (error)" />
                  <failure message="second" />
                </testcase>
                <testcase classname="XTTests.BTests" name="fine()" time="0.1" />
                <testcase classname="XTTests.BTests" name="off()" >
                  <skipped>not here</skipped>
                </testcase>
                """
            #expect(
                Unpassed.tests(log: "➜ Test off() skipped: \"not here\"\n", reports: [report], listed: Self.listed) == [
                    Test(test: "XTTests.BTests/named()", outcome: .failed, reason: "Expectation failed: 1 == 2 (error)"),
                    Test(test: "XTTests.BTests/off()", outcome: .skipped, reason: "not here"),
                ]
            )
        }

        @Test func `a name that two modules list stays without a module, so it stands for neither`() {
            let log = "Test Case 'ATests.testFail' started\nTest Case 'ATests.testFail' failed (0.1 seconds)\n"
            #expect(Unpassed.tests(log: log, listed: Self.listed + ["Other.ATests/testFail"]).map(\.test) == ["ATests/testFail"])
        }

        @Test func `only a fork's result that was measured names its tests`() {
            let failed = [Test(test: "A.B/c", outcome: .failed)]
            func result(_ owner: Swift.String, _ state: Sweep::Sweep.State) -> Sweep::Sweep.Result {
                .init(name: "alpha", owner: owner, state: state, detail: "", part: "linux-1").naming(failed)
            }
            #expect(result("rule-forks", .red).unpassed == failed)
            #expect(result("rule-forks", .green).naming([]).unpassed == [])
            #expect(result("rule-forks", .notrun).unpassed == nil)
            #expect(result("rule-codes", .red).unpassed == nil)
        }

        @Test func `a test whose measure block spreads too far is named as unmeasured, and proves no pass`() {
            let log = """
                Test Case 'ATests.testFail' started at 2026-12-24 18:36:52.309
                /w/fleet/xt/Tests/XTTests/a.swift:4: error: ATests.testFail : failed: The relative standard deviation of the measurements is 23.034% which is higher than the max allowed of 10.000%.
                Test Case 'ATests.testFail' failed (0.002 seconds)
                Test Case 'ATests.testPass' started at 2026-12-24 18:36:52.311
                Test Case 'ATests.testPass' passed (0.0 seconds)
                Test Suite 'All tests' failed at 2026-12-24 18:36:52.400
                \t Executed 2 tests, with 1 failure (0 unexpected) in 0.1 (0.1) seconds
                """
            #expect(Unpassed.tests(log: log, listed: Self.listed).map(\.outcome) == [.unmeasured])
            #expect(Fleet.Sweep.Proof(log: log) == .tests(ran: 1, passed: 1))
            #expect(Fleet.Sweep.Reason(log: log).failed.isEmpty)
        }
    }

    extension `Fleet.Sweep.Unpassed Tests` {
        @Test func `a test that no line explains says only that it did not end`() {
            #expect(Unpassed.tests(log: "Test Case 'A.a' started at x") == [.init(test: "A/a", outcome: .failed, reason: "it did not end")])
        }

        @Test func `a failure without a message has the text beneath it, an empty one has none`() {
            let report = """
                <testcase classname="A" name="a"><failure>it is &lt;off</failure></testcase>
                <testcase classname="A" name="b"><failure /></testcase>
                <testcase classname="A" name="c"><failure>cut
                """
            let found = Unpassed.tests(log: "", reports: [report])
            #expect(found.map(\.reason) == ["it is <off", nil, "cut"])
            #expect(Fleet.Sweep.XUnit.failures(in: [report]).map(\.message) == ["it is <off", "", "cut"])
        }

        @Test(
            arguments: [
                ("/a.swift:1: A: b.c : Test skipped - why", ("b.c", "why")), ("a.c : Test skipped", nil), ("/a.swift:1: error: A.a", nil),
                ("/a.swift:1: error: A.a : no : way", ("A.a", "no : way")), ("plain", nil),
            ] as [(Swift.String, (Swift.String, Swift.String)?)]
        )
        func `a line that explains a test has the test between its last colon and the reason`(line: Swift.String, said: (Swift.String, Swift.String)?) {
            let statement = Unpassed.statement(line)
            #expect(statement?.name == said?.0)
            #expect(statement?.text == said?.1)
        }

        @Test func `a test is written with its class, and its module where one alone lists it`() {
            #expect(Unpassed.canonical("free", among: []) == "free")
            #expect(Unpassed.canonical("A.a", among: ["M.A/a", "M.B/a"]) == "M.A/a")
            #expect(Unpassed.canonical("A.a", among: ["M.A/a", "N.A/a"]) == "A/a")
            #expect(Unpassed.canonical("-[M.A a]", among: []) == "M.A/a")
        }

        @Test func `a reason is cut at its limit`() {
            #expect(Unpassed.reason(Swift.String(repeating: "a", count: 400))?.count == 300)
        }
    }
#endif
