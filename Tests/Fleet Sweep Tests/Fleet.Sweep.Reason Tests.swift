#if Command
    import JSON
    import Fleet
    import Sweep
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Reason Tests` {
        @Test func `a compile error is named with its file and line`() throws {
            let log = """
                + swift build --enable-all-traits --scratch-path C:/b
                Building for debugging...
                [12/40] Compiling Kernel Bits.swift
                C:\\w\\fleet\\kernel\\Sources\\Kernel\\Bits.swift:41:17: error: cannot convert value of type 'Int' to expected argument type 'UInt8'
                     39 |     func narrow(_ value: Int) -> UInt8 {
                     40 |         let bits = value
                     41 |         return bits
                        |                 `- error: cannot convert value of type 'Int' to expected argument type 'UInt8'
                C:\\w\\fleet\\kernel\\Sources\\Kernel\\Bits.swift:52:9: error: cannot find 'width' in scope
                error: fatalError
                """
            let reason = Fleet.Sweep.Reason(log: log)
            #expect(reason.error == "fleet/kernel\\Sources\\Kernel\\Bits.swift:41:17: error: cannot convert value of type 'Int' to expected argument type 'UInt8'")
            #expect(reason.failed.isEmpty)
            #expect(reason.trap == nil)
            let text = try #require(reason.text)
            #expect(text.hasPrefix("error: fleet/kernel\\Sources\\Kernel\\Bits.swift:41:17: error: cannot convert"))
            #expect(text.contains("41 |         return bits"))
            #expect(!text.contains("cannot find 'width'"))
            #expect(text.count <= Fleet.Sweep.Reason.limit)
        }

        @Test func `a compile error a test prints as text is not taken for the package's own`() throws {
            let log = """
                ✘ Test `a refused connection is unmeasured`() recorded an issue at Inventory Tests.swift:62:13: Expectation failed: text.hasPrefix("UNMEASURED")
                red b fleet/b/Sources/B/b.swift:3:39: error: cannot find 'extra' in scope
                ✘ Test run with 2 tests in 1 suite failed after 0.003 seconds with 1 issue.
                """
            let reason = Fleet.Sweep.Reason(log: log)
            #expect(reason.error == nil)
            #expect(reason.failed == ["`a refused connection is unmeasured`()"])
            #expect(Fleet.Sweep.Reason.compiler("/w/work/fleet/json/Tests/JSON Macros Tests/JSON Macros Tests.swift:21:66: error: no"))
            #expect(!Fleet.Sweep.Reason.compiler("red b fleet/b/Sources/B/b.swift:3:39: error: cannot find 'extra' in scope"))
        }

        @Test func `what a test case was given is not taken for what the run did`() {
            let log = """
                ◇ Test case passing 1 argument log → "A/A.swift:9: Fatal error: Index out of range" to `a trap is named`(log:) started.
                ◇ Test case passing 1 argument log → "✘ Test "a cursor ends" recorded an issue at A.swift:3:9: 1 == 2
                M_Tests/P.swift:8: error: P.testBoth : failed
                A/A.swift:9: Fatal error: gone" to `failing tests are named`(log:) started.
                ✘ Test `a number parses`() recorded an issue at Parser Tests.swift:18:9: Expectation failed: (value → 12) == 13
                """
            let reason = Fleet.Sweep.Reason(log: log)
            #expect(reason.trap == nil)
            #expect(reason.failed == ["`a number parses`()"])
            #expect(reason.issues.count == 1)
        }

        @Test func `two failed Swift Testing tests are named`() throws {
            let log = """
                + swift test --enable-all-traits --scratch-path C:/b
                Build complete! (80.12s)
                ◇ Test run started.
                ◇ Suite `Parser Tests` started.
                ◇ Test `an empty input parses`() started.
                ◇ Test `a number parses`() started.
                ◇ Test `a string parses`() started.
                ✔ Test `an empty input parses`() passed after 0.001 seconds.
                ✘ Test `a number parses`() recorded an issue at Parser Tests.swift:18:9: Expectation failed: (value → 12) == 13
                ✘ Test `a number parses`() failed after 0.002 seconds with 1 issue.
                ✘ Test `a string parses`() recorded an issue at Parser Tests.swift:25:9: Expectation failed: (text → "a") == "b"
                ✘ Test `a string parses`() failed after 0.002 seconds with 1 issue.
                ✘ Suite `Parser Tests` failed after 0.003 seconds with 2 issues.
                ✘ Test run with 3 tests in 1 suite failed after 0.003 seconds with 2 issues.
                """
            let reason = Fleet.Sweep.Reason(log: log)
            #expect(reason.error == nil)
            #expect(reason.failed == ["`a number parses`()", "`a string parses`()"])
            #expect(reason.failures == 2)
            #expect(reason.trap == nil)
            let text = try #require(reason.text)
            #expect(text.hasPrefix("failed (2): `a number parses`(), `a string parses`()"))
            #expect(text.contains("Parser Tests.swift:18:9: Expectation failed: (value → 12) == 13"))
            #expect(text.contains("Parser Tests.swift:25:9: Expectation failed"))
        }

        @Test func `a trap names the test that was running and its message, ahead of a long tail`() throws {
            let tail = (1...60).map { "[\($0)/60] Linking an unrelated product \($0)" }.joined(separator: "\n")
            let log = """
                + swift test --enable-all-traits --scratch-path C:/b
                ◇ Test run started.
                ◇ Test `bits round`() started.
                ✔ Test `bits round`() passed after 0.001 seconds.
                ◇ Test `a wide value narrows`() started.
                Swift/Integers.swift:3729: Fatal error: Not enough bits to represent the passed value
                Current stack trace:
                0    libswiftCore.dll  _assertionFailure
                error: Exited with unexpected signal code 3
                \(tail)
                """
            let reason = Fleet.Sweep.Reason(log: log)
            #expect(reason.running == ["`a wide value narrows`()"])
            #expect(reason.trap == "Swift/Integers.swift:3729: Fatal error: Not enough bits to represent the passed value")
            #expect(reason.failed.isEmpty)
            let text = try #require(reason.text)
            #expect(text.hasPrefix("trapped while `a wide value narrows`() ran: Swift/Integers.swift:3729: Fatal error: Not enough bits to represent the passed value"))
            #expect(text.contains("◇ Test `a wide value narrows`() started."))
            #expect(!text.contains("Linking an unrelated product 60"))
            #expect(text.count <= Fleet.Sweep.Reason.limit)
        }

        @Test func `a log with no error, failure or trap gives no reason`() {
            #expect(Fleet.Sweep.Reason(log: "Build complete!\n✔ Test run with 2 tests passed after 0.1 seconds.").text == nil)
        }

        @Test func `more than ten failed tests are counted and the reason stays within its limit`() throws {
            let log = (1...30).map { "✘ Test `case \($0)`() failed after 0.001 seconds with 1 issue." }.joined(separator: "\n")
            let reason = Fleet.Sweep.Reason(log: log)
            #expect(reason.failed.count == Fleet.Sweep.Reason.most)
            #expect(reason.failures == 30)
            let text = try #require(reason.text)
            #expect(text.contains(" and 20 more"))
            #expect(text.count <= Fleet.Sweep.Reason.limit)
        }
    }

    extension `Fleet.Sweep.Reason Tests` {
        @Test func `every failed test keeps its issue line in full, past the limit of the excerpt`() throws {
            let message = Swift.String(repeating: "x", count: 700)
            let issues = (1...12).map { "✘ Test `case \($0)`() recorded an issue at Parser Tests.swift:\($0):9: Expectation failed: \(message) \($0)" }
            let log = issues.joined(separator: "\n")
            let reason = Fleet.Sweep.Reason(log: log)
            #expect(reason.issues == issues)
            let text = try #require(reason.text)
            for issue in issues { #expect(text.contains(issue)) }
        }

        @Test func `XCTest issue lines are kept`() throws {
            let log = """
                Test Case 'Parser.testNumber' started at 2026-12-22 07:00:00.000
                /w/work/fleet/parser/Tests/Parser Tests/Parser.swift:12: error: Parser.testNumber : XCTAssertEqual failed: ("12") is not equal to ("13")
                Test Case 'Parser.testNumber' failed (0.001 seconds)
                """
            let reason = Fleet.Sweep.Reason(log: log)
            #expect(reason.issues == [#"fleet/parser/Tests/Parser Tests/Parser.swift:12: error: Parser.testNumber : XCTAssertEqual failed: ("12") is not equal to ("13")"#])
        }

        @Test func `a log with Windows line ends is read line by line`() throws {
            let log = [
                "◇ Test run started.",
                "✘ Test `a number parses`() recorded an issue at Parser Tests.swift:18:9: Expectation failed: false",
                "✘ Test `a number parses`() failed after 0.002 seconds with 1 issue.",
                "C:\\w\\fleet\\clock\\Sources\\Clock.swift:33:25: error: expression uses unsafe constructs",
            ].joined(separator: "\r\n")
            let reason = Fleet.Sweep.Reason(log: log)
            #expect(reason.failed == ["`a number parses`()"])
            #expect(reason.issues.count == 1)
            #expect(reason.error == "fleet/clock\\Sources\\Clock.swift:33:25: error: expression uses unsafe constructs")
        }

        @Test func `a red result takes the reason as its detail, and other results stay as they are`() {
            let log = "Sources/A/A.swift:3:5: error: cannot find 'b' in scope"
            let red = Sweep::Sweep.Result(name: "a", owner: "stack", state: .red, detail: "build exited with status 1", part: "g1")
            var given = red
            given.detail = "error: Sources/A/A.swift:3:5: error: cannot find 'b' in scope\nlog:\nSources/A/A.swift:3:5: error: cannot find 'b' in scope"
            #expect(Fleet.Sweep.Reason.result(red, log: log) == given)
            var hung = red
            hung.detail = "test hung: no output for 900 s; its last line: x"
            #expect(Fleet.Sweep.Reason.result(hung, log: log) == hung)
            let green = Sweep::Sweep.Result(name: "a", owner: "stack", state: .green, detail: "", part: "g1")
            #expect(Fleet.Sweep.Reason.result(green, log: log) == green)
        }
    }

    extension `Fleet.Sweep.Reason Tests` {
        typealias Reason = Fleet.Sweep.Reason

        @Test func `an issue is named once, ten of one test are, and the rest are counted`() {
            let lines = (1...12).map { "✘ Test a() recorded an issue at A.swift:\($0):1: no" }
            let reason = Reason(log: (lines + lines.prefix(2)).joined(separator: "\n"))
            #expect(reason.issues == Swift.Array(lines.prefix(10)))
            #expect(reason.unshown == 2)
            #expect(reason.text?.contains("\nand 2 more issues") == true)
            #expect(Reason(log: lines.prefix(10).joined(separator: "\n")).text?.contains("more issues") == false)
        }

        @Test func `a trap outside a test names none, and one among many names the last ten`() {
            #expect(Reason(log: "Fatal error: a").text == "trapped: Fatal error: a\nlog:\nFatal error: a")
            let started = (1...12).map { "◇ Test t\($0)() started." }.joined(separator: "\n")
            #expect(Reason(log: started + "\nFatal error: a").running == (3...12).map { "t\($0)()" })
        }

        @Test func `the excerpt has the lines around each mark, once, and a mark where lines are left out`() {
            let plain = (0...20).map { "line \($0)" }
            var log = plain
            log[4] = "✘ Test a() failed after 0.1 seconds"
            log[5] = "Fatal error: b"
            log[7] = " "
            #expect(Reason(log: log.joined(separator: "\n")).lines == ["…", "line 2", "line 3", log[4], log[5], "line 6"])
            log = plain
            log[0] = "/a/A.swift:1:2: error: c"
            log[9] = "✘ Test a() recorded an issue at A.swift:1:1: d"
            #expect(Reason(log: log.joined(separator: "\n")).lines == [log[0], "line 1", "line 2", "line 3", "line 4", "…", log[9], "line 10"])
            #expect(Reason(log: "Fatal error: b").lines == ["Fatal error: b"])
        }

        @Test(
            arguments: [
                ("Test Case 'A.a' started at x", "A.a", .started), ("Test Case 'A.a' passed (0.1 seconds)", "A.a", .passed),
                ("Test Case 'A.a' skipped (0.1 seconds)", "A.a", .skipped), ("Test Case 'A.a' failed (0.1 seconds)", "A.a", .failed),
                ("◇ Test a() with 2 test cases started.", "a()", .started), ("➜ Test a() skipped.", "a()", .skipped),
            ] as [(Swift.String, Swift.String, Reason.Event)]
        )
        func `a line of either test library names its test and what happened`(line: Swift.String, name: Swift.String, event: Reason.Event) {
            let test = Reason.test(line)
            #expect(test?.name == name)
            #expect(test?.event == event)
        }

        @Test(arguments: [
            "Test Case 'A.a started", "Test Case 'A.a' measured", "◇ Test run started.", "◇ Test  started.", "◇ Test a() waits", "note: Test a() started.", "",
        ])
        func `another line names no test`(line: Swift.String) {
            #expect(Reason.test(line) == nil)
        }

        @Test(arguments: [
            ("/w/fleet/a/b.swift: no", "fleet/a/b.swift: no"), ("at '/w/checkouts/a' and /w/fleet/b", "at 'checkouts/a' and fleet/b"),
            ("\"C:\\w\\fleet\\a\"", "\"fleet/a\""), ("fleet/a", "fleet/a"),
        ])
        func `a path starts at the folder of the packages, and what stands before it stays`(line: Swift.String, short: Swift.String) {
            #expect(Reason.shortened(line) == short)
        }
    }

    extension `Fleet.Sweep.Reason Tests` {
        @Test func `an issue of a test that is not said to have failed stands alone`() {
            let line = "/w/a b.swift:1: error: A.a : no"
            #expect(Reason(log: line).text == "issues:\n\(line)")
        }
    }

    extension `Fleet.Sweep.Reason Tests` {
        @Test(arguments: ["passed", "skipped", "failed"])
        func `a test that ended does not run any more when the program stops`(end: Swift.String) {
            let log = """
                Test Case 'A.a' started at x
                Test Case 'A.b' started at x
                Test Case 'A.a' \(end) (0.1 seconds)
                Fatal error: c
                """
            #expect(Reason(log: log).running == ["A.b"])
        }

        @Test func `a test whose measure block spreads too far runs until it ends, too`() {
            let unmeasured = "/w/a.swift:4: error: A.a : failed: The relative standard deviation of the measurements is 23.034% which is higher than the max allowed of 10.000%."
            let started = "Test Case 'A.a' started at x\n\(unmeasured)"
            #expect(Reason(log: "\(started)\nFatal error: c").running == ["A.a"])
            #expect(Reason(log: "\(started)\nTest Case 'A.a' failed (0.1 seconds)\nFatal error: c").running.isEmpty)
        }

        @Test func `the excerpt has the two lines before a failed test, for the first ten`() {
            func failed(_ count: Swift.Int) -> [Swift.String] {
                (1...count).flatMap { ["far \($0)", "near \($0)", "last \($0)", "✘ Test t\($0)() failed after 0.1 seconds"] }
            }
            #expect(Reason(log: failed(1).joined(separator: "\n")).lines == ["…", "near 1", "last 1", "✘ Test t1() failed after 0.1 seconds"])
            let lines = Reason(log: failed(12).joined(separator: "\n")).lines
            #expect(lines.contains("near 10"))
            #expect(!lines.contains("near 11"))
        }

        @Test func `a line of the excerpt that just fits is taken, and one longer is not`() throws {
            func text(_ last: Swift.Int) throws -> Swift.String {
                let full = Swift.String(repeating: "a", count: 300)
                let trap = "Fatal error: " + Swift.String(repeating: "b", count: 287)
                let log = [full, full, full, trap, full, Swift.String(repeating: "z", count: last)]
                return try #require(Reason(log: log.joined(separator: "\n")).text)
            }
            let fits = try text(180)
            #expect(fits.count == Reason.limit)
            #expect(fits.hasSuffix("z"))
            #expect(try !text(181).contains("z"))
        }

        @Test(arguments: [("◇  Test a() started.", true), ("◇   Test a() started.", false)])
        func `a test is named within the first three characters of its line`(line: Swift.String, isNamed: Swift.Bool) {
            #expect((Reason.test(line) != nil) == isNamed)
        }
    }
#endif
