#if Command
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Testing

    extension Fleet.Sweep.Notrun {
        @Suite struct Test {
            @Test
            func `the packages that did not run are counted for each cause`() throws {
                let results = try [
                    #"{"name":"a","state":"green","detail":"its tests pass"}"#,
                    #"{"name":"b","state":"notrun","detail":"the build was killed (round 1); it may have run out of memory"}"#,
                    #"{"name":"c","state":"notrun","detail":"the build was killed (round 2); it may have run out of memory"}"#,
                    #"{"name":"d","state":"notrun","detail":"the build wrote no output for 900 s: build-1.log"}"#,
                ].map { try JSON.parse($0) }
                let notrun = Fleet.Sweep.Notrun(results: results)
                #expect(notrun.causes == ["the build was killed": ["b", "c"], "the build wrote no output for 900 s": ["d"]])
                let summary = notrun.summary(of: "linux", among: 4)
                #expect(summary.hasPrefix("3 of the 4 packages of the linux sweep did not run.\n"))
                #expect(summary.contains("| 2 | the build was killed | b, c |\n| 1 | the build wrote no output for 900 s | d |\n"))
            }

            @Test
            func `a part whose machine was lost is named with the packages it took with it`() throws {
                let plan = Fleet.Composition.Plan(
                    json: try JSON.parse(#"{"parts":[{"id":"linux-1","tested":["a"]},{"id":"linux-2","tested":["c","b"]},{"id":"linux-3","tested":["d"]}]}"#)
                )
                let results = try [#"{"name":"a","state":"green","part":"linux-1"}"#, #"{"name":"d","state":"red","part":"linux-3"}"#].map { try JSON.parse($0) }
                let lost = Fleet.Sweep.Notrun.lost(by: plan, results: results)
                #expect(Fleet.Sweep.Notrun(results: lost).causes == ["its part (linux-2) ended without a result": ["b", "c"]])
                let summary = Fleet.Sweep.Notrun(results: results + lost).summary(of: "linux", among: 4)
                #expect(summary.hasPrefix("2 of the 4 packages of the linux sweep did not run.\n"))
                #expect(summary.contains("| 2 | its part (linux-2) ended without a result | b, c |\n"))
                #expect(!Fleet.Sweep.Fixture.measured(results: lost, planned: true))
            }

            @Test
            func `a sweep in which every package ran says so`() {
                #expect(Fleet.Sweep.Notrun(results: []).summary(of: "linux", among: 0) == "Every one of the 0 packages of the linux sweep ran.\n")
            }
        }
    }

    extension Fleet.Sweep.Notrun.Test {
        @Test
        func `a cause keeps its table, and more than ten packages are cut short`() throws {
            let results = try (10...20).map { try JSON.parse(#"{"name":"p\#($0)","state":"notrun","detail":"a|b|"}"#) }
            let summary = Fleet.Sweep.Notrun(results: results).summary(of: "linux", among: 20)
            #expect(summary.hasSuffix("| 11 | a\\|b\\| | p10, p11, p12, p13, p14, p15, p16, p17, p18, p19, … |\n"))
            let ten = Fleet.Sweep.Notrun(results: Swift.Array(results.prefix(10))).summary(of: "linux", among: 20)
            #expect(ten.hasSuffix("p18, p19 |\n"))
        }
    }
#endif
