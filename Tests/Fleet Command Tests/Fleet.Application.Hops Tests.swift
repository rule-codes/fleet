#if Command
    import Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Test
    func `a counted hop suite is release-only and reads hops`() {
        let counted = """
            #if !os(Windows) && !DEBUG
                extension Kernel.Event.Actor {
                    @Suite(.serialized)
                    struct Performance {}
                }
                let lent = actor.hops.subtract.saturating(before)
            #endif
            """
        #expect(Fleet.Application.Hops.isCountedSuite(counted))
        #expect(Fleet.Application.Allocations.suite(in: counted) == "Performance")
        #expect(!Fleet.Application.Hops.isCountedSuite("#if !os(Windows)\nlet x = actor.hops\n#endif\n"))
        #expect(!Fleet.Application.Hops.isCountedSuite("#if !DEBUG\nlet x = 1\n#endif\n"))
    }

    @Test
    func `a missing hop suite is named as such, and other verdicts keep their line`() {
        #expect(Fleet.Application.Hops.line(.noSuite).contains("counted hop suite"))
        #expect(Fleet.Application.Hops.line(.pass(tests: 2)) == Fleet.Application.Allocations.Verdict.pass(tests: 2).line)
    }

    @Test
    func `hops takes --lines and --check`() throws {
        let command = try Command.parse(Fleet.Application.Hops.self, from: ["--lines", "--check"], initial: .init())
        #expect(command.lines)
        #expect(command.check)
        #expect(!command.all)
    }

    @Test
    func `hops takes --json`() throws {
        let command = try Command.parse(Fleet.Application.Hops.self, from: ["--json"], initial: .init())
        #expect(command.json)
    }
#endif
