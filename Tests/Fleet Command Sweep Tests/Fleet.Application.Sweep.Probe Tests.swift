#if Command
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Probe {
        @Suite struct Test {
            @Test
            func `the probe tests the first head at a commit that does not exist`() throws {
                let heads = try JSON.parse(#"[{"name":"a","owner":"o","sha":"1234"},{"name":"b","sha":"5678"}]"#)
                let work = try #require(Fleet.Application.Sweep.Probe.work(heads: heads))
                #expect(work.heads.array?.count == 1)
                #expect(Swift.String(work.heads[0]["name"]) == "a")
                #expect(Swift.String(work.heads[0]["owner"]) == "o")
                #expect(Swift.String(work.heads[0]["sha"]) == Swift.String(repeating: "0", count: 40))
                let part = work.plan["parts"][0]
                #expect(Swift.String(part["id"]) == "probe")
                #expect(part["members"].array?.map { Swift.String($0) } == ["a"])
                #expect(part["tested"].array?.map { Swift.String($0) } == ["a"])
            }

            @Test
            func `no heads give no probe`() throws {
                #expect(Fleet.Application.Sweep.Probe.work(heads: try JSON.parse("[]")) == nil)
                #expect(Fleet.Application.Sweep.Probe.work(heads: try JSON.parse("[1]")) == nil)
            }

            #if !os(Windows)
                @Test(.hang)
                func `the command writes the heads, the plan and an empty graph, and refuses heads without a repository`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write(#"[{"name":"a","owner":"o","sha":"1234"}]"#, to: "work/heads.json")
                    let zeros = Swift.String(repeating: "0", count: 40)
                    let ended = try await stage.run("sweep", "probe", "--into", "made/probe")
                    #expect(ended.out == "probe: a at \(zeros)\n")
                    #expect(try stage.text("made/probe/heads.json") == #"[{"name":"a","owner":"o","sha":"\#(zeros)"}]"#)
                    #expect(try stage.text("made/probe/plan.json") == #"{"parts":[{"id":"probe","members":["a"],"tested":["a"]}]}"#)
                    #expect(try stage.text("made/probe/graph.json") == "{}")
                    try stage.write("[]", to: "none.json")
                    let none = try await stage.run("sweep", "probe", "--heads", "none.json", exit: 2)
                    #expect(none.err == "rule codes sweep probe: \(Fleet.Error.configuration("none.json names no repository"))\n")
                }
            #endif
        }
    }
#endif
