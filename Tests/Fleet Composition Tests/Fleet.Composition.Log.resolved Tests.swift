#if Command
    import Fleet
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Composition

    @Suite(.instance) struct `Fleet.Composition.Log.resolved Tests` {
        typealias Log = Fleet.Composition.Log

        @Test func `the revision of each dependency is kept as SwiftPM prints it, once and without colour`() {
            let line = "Working copy of https://github.com/rule-codes/array resolved at main (abc1234)"
            let log = "Fetching a\n\(line)\n\u{1B}[1m\(line)\u{1B}[0m\nWorking copy of x\nBuild complete!\n"
            #expect(Log.resolved(in: log) == [line])
            #expect(Log.resolved(in: "Build complete!").isEmpty)
        }

        @Test func `a run that ended by an unread report alone has ended, and one that failed or crashed has not`() {
            let unread = "error: Line 18: xmlParseEntityRef: no name\n"
            let passed = "✔ Test run with 84 tests in 1 suite passed after 0.003 seconds.\n"
            #expect(Log.ended(exit: 0, passed))
            #expect(Log.ended(exit: 1, unread + passed))
            #expect(!Log.ended(exit: 1, passed))
            #expect(!Log.ended(exit: 139, unread + passed))
            #expect(!Log.ended(exit: 1, unread + "error: Exited with unexpected signal code 11\n"))
            #expect(!Log.ended(exit: 1, unread + "✘ Test run with 1 test in 1 suite failed after 0.1 seconds with 1 issue.\n"))
        }
    }
#endif
