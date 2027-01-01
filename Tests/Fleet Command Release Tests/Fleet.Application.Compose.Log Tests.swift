#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Compose.Log {
        @Suite struct Test {
            typealias Log = Fleet.Application.Compose.Log

            @Test(arguments: [(Log(round: 2), "build-2.log"), (Log(round: 12, stage: 3), "build-12-stage-3.log")])
            func `a log's name gives the log back`(log: Log, name: Swift.String) {
                #expect(log.name == name)
                #expect(Log(name: name) == log)
            }

            @Test(arguments: [
                "resolve-1.log", "build-.log", "build-1-stage-.log", "build-1.txt", "build-+1.log", "build-:.log", "build-/.log", "build-1-stage-2-stage-3.log", "build-99999999999999999999.log",
            ])
            func `another file is no build's log`(name: Swift.String) {
                #expect(Log(name: name) == nil)
            }

            @Test
            func `the newest log is of the last round, and there the whole build's after its stages'`() {
                let names = ["build-1.log", "build-2-stage-1.log", "build-2-stage-10.log", "build-2-stage-9.log", "resolve-3.log"]
                #expect(Log.newest(among: names) == Log(round: 2, stage: 10))
                #expect(Log.newest(among: names + ["build-2.log"]) == Log(round: 2))
                #expect(Log.newest(among: ["resolve-1.log"]) == nil)
            }
        }
    }
#endif
