#if Command
    import JSON
    import Rule
    import Rule_Limits
    import Testing

    @Suite struct `Rule.Limits.Run Tests` {
        static func program(_ name: Swift.String, ended isEnded: Swift.Bool) throws -> Rule.Limits.Program {
            let records =
                [
                    try `Rule.Limits.Stream Tests`.test("one", line: 3), try JSON.parse(#"{"kind":"event","payload":{"kind":"runStarted"},"version":0}"#),
                    try `Rule.Limits.Stream Tests`.event("testStarted", "one", line: 3, at: 1),
                ]
                + (isEnded
                    ? [
                        try `Rule.Limits.Stream Tests`.event("testEnded", "one", line: 3, at: 2),
                        try JSON.parse(#"{"kind":"event","payload":{"kind":"runEnded"},"version":0}"#),
                    ] : [])
            return .init(name: name, stream: .init(records, root: "/kit"))
        }

        static func run(code: Swift.Int32, late: Swift.Bool = false, log: Swift.String = "", killed: Swift.Int = 0) throws -> Rule.Limits.Run {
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

        @Test func `a failed run whose programs all ended says nothing more`() throws {
            let run = Rule.Limits.Run(code: 1, limit: .seconds(60), isLate: false, programs: [try Self.program("B Tests", ended: true)], log: "", killed: 0)
            #expect(run.lines == [])
        }

        @Test func `a program is named by its file of events`() {
            #expect(Rule.Limits.Program.name(ofEvents: "event-stream-2-Rule Command Tests.jsonl") == "Rule Command Tests")
            #expect(Rule.Limits.Program.name(ofEvents: "events.jsonl") == nil)
        }
    }
#endif
