#if Command
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Sweep

    extension Fleet.Sweep.Times {
        @Suite struct Test {
            @Test
            func `the longest time a result states is what its repository takes`() throws {
                let record = try JSON.parse(
                    #"""
                    {"results": [
                    {"name": "a", "seconds": 3328},
                    {"name": "a", "seconds": 100},
                    {"name": "b", "seconds": 1800},
                    {"name": "c", "test_seconds": 5000},
                    {"name": "d"}
                    ]}
                    """#
                )
                let times = Fleet.Sweep.Times(results: record["results"].array ?? [])
                #expect(times.seconds == ["a": 3328, "b": 1800])
                #expect(times.most(of: 3600) == ["a"])
                #expect(Fleet.Sweep.Times(json: times.json) == times)
            }
        }
    }

    extension Fleet.Sweep.Times.Test {
        @Test
        func `times that are no object are none`() {
            #expect(Fleet.Sweep.Times(json: .string("a")).seconds.isEmpty)
        }
    }
#endif
