#if Command
    import JSON
    import Fleet
    import Fleet_Limits
    import Test
    import Test_Apple_Stream
    import Testing

    @Suite struct `Fleet.Limits.Run Tests` {
        static func test(_ name: Swift.String, line: Swift.Int) throws -> JSON {
            try JSON.parse(
                #"{"kind":"test","payload":{"id":"A.\#(name)()/A Tests.swift:\#(line):6","kind":"function","name":"\#(name)()","#
                    + #""sourceLocation":{"_filePath":"/kit/Tests/A Tests/A Tests.swift","line":\#(line)}},"version":0}"#
            )
        }

        static func event(_ kind: Swift.String, _ name: Swift.String, line: Swift.Int, at instant: Swift.Double) throws -> JSON {
            try JSON.parse(
                #"{"kind":"event","payload":{"kind":"\#(kind)","testID":"A.\#(name)()/A Tests.swift:\#(line):6","#
                    + #""instant":{"absolute":\#(instant)}},"version":0}"#
            )
        }

        static func program(_ name: Swift.String, ended isEnded: Swift.Bool) throws -> Fleet.Limits.Program {
            let records =
                [
                    try Self.test("one", line: 3), try JSON.parse(#"{"kind":"event","payload":{"kind":"runStarted"},"version":0}"#),
                    try Self.event("testStarted", "one", line: 3, at: 1),
                ]
                + (isEnded
                    ? [
                        try Self.event("testEnded", "one", line: 3, at: 2),
                        try JSON.parse(#"{"kind":"event","payload":{"kind":"runEnded"},"version":0}"#),
                    ] : [])
            return .init(name: name, stream: .init(records, root: "/kit"))
        }

        static func run(code: Swift.Int32, late: Swift.Bool = false, log: Swift.String = "", killed: Swift.Int = 0) throws -> Fleet.Limits.Run {
            .init(
                code: code,
                limit: .seconds(60),
                isLate: late,
                programs: [try program("A Tests", ended: false), try program("B Tests", ended: true)],
                log: log,
                killed: killed
            )
        }

        @Test func `a run past its limit names the tests that had begun and not ended, XCTest's too`() throws {
            let log = "Test Case 'M.C/testA' started at 1\nTest Case 'M.C/testA' passed (0.1 seconds)\nTest Case 'M.C/testB' started at 2\n"
            #expect(
                try Self.run(code: 124, late: true, log: log).lines == [
                    "the tests did not end within 60 s, so they were stopped; begun and not ended:",
                    "  one() (Tests/A Tests/A Tests.swift:3)", "  M.C/testB",
                ]
            )
        }

        @Test func `a test program that ended early is named with its signal, or with why no signal is known`() throws {
            #expect(try Self.run(code: 0).lines == [])
            let crashed = try Self.run(code: 1, log: "error: Exited with unexpected signal code 11\n").lines
            #expect(crashed.first == "the test program A Tests ended before its tests did, by signal 11; begun and not ended:")
            #expect(crashed.last == "  one() (Tests/A Tests/A Tests.swift:3)")
            #expect(try Self.run(code: 1, killed: 2).lines.first?.contains("(SIGKILL): processes the kernel killed for lack of memory during the run: 2") == true)
            #expect(try Self.run(code: 1).lines.first?.contains("without a crash") == true)
        }

        @Test func `XCTest's open cases are named where no program tells of its own`() throws {
            let programs = [try Self.program("B Tests", ended: true)]
            let log = "Test Case 'M.C/testB' started at 2\nunexpected signal code 6\nunexpected signal code 11\n"
            let run = Fleet.Limits.Run(code: 1, limit: .seconds(60), isLate: false, programs: programs, log: log, killed: 0)
            #expect(run.lines == ["a test program ended before its tests did, by signal 6 or 11; begun and not ended:", "  M.C/testB"])
            let late = Fleet.Limits.Run(code: 124, limit: .seconds(60), isLate: true, programs: programs, log: "", killed: 0)
            #expect(late.lines == ["the tests did not end within 60 s, so they were stopped; no test had begun without ending"])
            let both = try Self.run(code: 1, log: log).lines
            #expect(both.count == 2)
            #expect(both.first?.hasPrefix("the test program A Tests ended") == true)
        }

        @Test func `a test without a place is named alone`() throws {
            let records = [
                try JSON.parse(#"{"kind":"test","payload":{"id":"a","kind":"function"}}"#), try JSON.parse(#"{"kind":"event","payload":{"kind":"runStarted"}}"#),
                try JSON.parse(#"{"kind":"event","payload":{"kind":"testStarted","testID":"a","instant":{"absolute":1}}}"#),
            ]
            let program = Fleet.Limits.Program(name: "A Tests", stream: .init(records, root: "/kit"))
            let run = Fleet.Limits.Run(code: 1, limit: .seconds(60), isLate: false, programs: [program], log: "", killed: 0)
            #expect(run.lines.last == "  a")
        }

        @Test func `a failed run whose programs all ended says nothing more`() throws {
            let run = Fleet.Limits.Run(code: 1, limit: .seconds(60), isLate: false, programs: [try Self.program("B Tests", ended: true)], log: "", killed: 0)
            #expect(run.lines == [])
        }

        @Test func `a program is named by its file of events`() {
            #expect(Fleet.Limits.Program.name(ofEvents: "event-stream-2-Fleet Command Tests.jsonl") == "Fleet Command Tests")
            for file in ["events.jsonl", "event-stream-2-.jsonl", "event-stream-2-A Tests.json", "event-stream-x-A Tests.jsonl", "event-stream-.jsonl"] {
                #expect(Fleet.Limits.Program.name(ofEvents: file) == nil, "\(file)")
            }
            #expect(Fleet.Limits.Program.name(ofEvents: "event-stream-10-A-B Tests.jsonl") == "A-B Tests")
        }

        @Test func `each signal is named once, lowest first`() {
            let log = "Exited with unexpected signal code 11\nx\r\nunexpected signal code 6, twice\nunexpected signal code 11\nunexpected signal code none\n"
            #expect(Fleet.Limits.Run.signals(in: log) == [6, 11])
        }

        @Test func `an XCTest case is open from its start until it passed, failed or was skipped`() {
            let started = ["a", "b", "c", "d"].map { "Test Case 'M.C/\($0)' started at 1\n" }.joined()
            #expect(Fleet.Limits.Run.cases(in: started) == ["M.C/a", "M.C/b", "M.C/c", "M.C/d"])
            let ended = "x: Test Case 'M.C/a' passed (1 s)\nTest Case 'M.C/b' failed (1 s)\nTest Case 'M.C/c' skipped (1 s)\nTest Case 'M.C/d' runs\nTest Case 'M.C/d\n"
            #expect(Fleet.Limits.Run.cases(in: started + ended) == ["M.C/d"])
        }
    }
#endif
