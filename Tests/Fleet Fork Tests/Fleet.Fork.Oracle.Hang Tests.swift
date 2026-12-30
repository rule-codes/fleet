#if Command
    import Fleet
    import Fleet_Fork
    import Testing

    @Suite struct `Fleet.Fork.Oracle.Hang Tests` {
        @Test
        func `a test that started and did not end is named from the events, without its file`() {
            let events = [
                Self.event("testStarted", "M.S"),
                Self.event("testStarted", "M.S/done()/A.swift:1:2"),
                Self.event("testStarted", "M.S/`a hang`()/A.swift:3:4"),
                Self.event("testEnded", "M.S/done()/A.swift:1:2"),
                Self.event("testStarted", "M.free()/A.swift:5:6"),
                Self.event("testSkipped", "M.free()/A.swift:5:6"),
                "{\"kind\":\"test\",\"payload\":{}}",
                "not a record",
            ].joined(separator: "\n")
            #expect(Fleet.Fork.Oracle.Hang.unended(in: events) == ["M.S/`a hang`()"])
        }

        @Test
        func `of the tests that did not end, those with a case under way are the ones that run`() {
            let waiting = [Self.event("testStarted", "M.S/first()/A.swift:1:2"), Self.event("testStarted", "M.S/second()/A.swift:3:4")]
            let running =
                waiting + [
                    Self.event("testCaseStarted", "M.S/first()/A.swift:1:2"), Self.event("testCaseEnded", "M.S/first()/A.swift:1:2"),
                    Self.event("testCaseStarted", "M.S/second()/A.swift:3:4"),
                ]
            #expect(Fleet.Fork.Oracle.Hang.running(in: running.joined(separator: "\n")) == ["M.S/second()"])
            #expect(Fleet.Fork.Oracle.Hang.running(in: waiting.joined(separator: "\n")) == ["M.S/first()", "M.S/second()"])
        }

        @Test
        func `an XCTest test is named from the command of the process that still runs it`() {
            let running = """
                /a/b.build/M-test-runner M.X/testStuck
                /Applications/Xcode.app/usr/bin/xctest -XCTest M.Y/testOther /a/M.xctest
                /usr/bin/env sleep 100
                """
            #expect(Fleet.Fork.Oracle.Hang.xctest(in: running) == ["M.X/testStuck", "M.Y/testOther"])
        }

        @Test
        func `where no test is named, the last lines of the log are`() {
            let hang = Fleet.Fork.Oracle.Hang(limit: "no output for 600 s", events: "", running: "", log: "one\ntwo")
            #expect(hang.message.contains("no output for 600 s"))
            #expect(hang.message.hasSuffix("one | two"))
        }

        @Test
        func `where the events name nothing, the tests come from the log, and a started one asks for a serial run`() {
            let log = """
                ◇ Test run started.
                ◇ Suite S started.
                ◇ Test done() started.
                ◇ Test stuck() started.
                ◇ Test "a b" started.
                ◇ Test case passing 1 argument value → 1 to many(_:) started.
                ◇ Test many(_:) started.
                ✘ Test stuck() recorded an issue at A.swift:1: it failed after all
                ✔ Test done() passed after 0.001 seconds.
                ✘ Test many(_:) with 2 test cases failed after 0.001 seconds.
                Test Case '-[M.X testStuck]' started.
                """
            let hang = Fleet.Fork.Oracle.Hang(limit: "no output for 600 s", events: "", running: "", log: log)
            #expect(hang.tests == ["stuck()", "\"a b\""])
            #expect(hang.half == hang.tests)
            let ended = Fleet.Fork.Oracle.Hang(limit: "l", events: "", running: "", log: "◇ Test a() started.\n✔ Test a() passed after 1 seconds.")
            #expect(ended.tests.isEmpty)
            #expect(ended.half == [])
            #expect(Fleet.Fork.Oracle.Hang(limit: "l", events: "", running: "/a/b M.X/testStuck", log: log).half == nil)
        }

        static func event(_ kind: Swift.String, _ test: Swift.String) -> Swift.String {
            "{\"kind\":\"event\",\"payload\":{\"kind\":\"\(kind)\",\"testID\":\"\(test)\"},\"version\":0}"
        }

        @Test
        func `the message names twenty tests and counts the rest`() {
            func message(_ count: Swift.Int) -> Swift.String {
                let log = (1...count).map { "◇ Test t\($0)() started." }.joined(separator: "\n")
                return Fleet.Fork.Oracle.Hang(limit: "l", events: "", running: "", log: log).message
            }
            #expect(message(20).hasSuffix("started and not ended: \((1...20).map { "t\($0)()" }.joined(separator: ", "))"))
            #expect(message(22).hasSuffix("t20() and 2 more"))
        }

        @Test
        func `a case that is under way twice runs until both ended, and one that ends before it started runs`() {
            let test = "M.S/first()/A.swift:1:2"
            func running(_ kinds: Swift.String...) -> [Swift.String] {
                let events = [Self.event("testStarted", test), Self.event("testStarted", "M.S/other()/A.swift:3:4")]
                return Fleet.Fork.Oracle.Hang.running(in: (events + kinds.map { Self.event($0, test) }).joined(separator: "\n"))
            }
            #expect(running("testCaseStarted", "testCaseStarted", "testCaseEnded") == ["M.S/first()"])
            #expect(running("testCaseStarted", "testCaseCancelled") == ["M.S/first()", "M.S/other()"])
            #expect(running("testCaseEnded", "testCaseStarted") == ["M.S/first()"])
            #expect(running("testCaseSkipped") == ["M.S/first()", "M.S/other()"])
        }

        @Test
        func `a line that is no event, or an event of no test, says nothing of what runs`() {
            let events = [
                "{\"testCase", "{\"payload\":{\"kind\":\"testCaseStarted\",\"testID\":\"M.S\"}}", Self.event("testStarted", "M.S/first()/A.swift:1:2"),
            ]
            #expect(Fleet.Fork.Oracle.Hang.running(in: events.joined(separator: "\n")) == ["M.S/first()"])
        }

        @Test
        func `a log's end takes away the longest name that fits, and one of two tests of one name`() {
            let log = """
                ◇ Test a started.
                ◇ Test a b started.
                ◇ Test a b c started.
                ◇ Test done() started.
                ◇ Test done() started.
                ✔ Test a b passed after 1 seconds.
                ✔ Test done() passed after 1 seconds.
                ✔ Test unknown() passed after 1 seconds.
                """
            #expect(Fleet.Fork.Oracle.Hang.logged(in: log).unended == ["a", "a b c", "done()"])
        }
    }
#endif
