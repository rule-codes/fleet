#if Command
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Going {
        @Suite struct Test {
            @Test
            func `only a run below this one is still going`() throws {
                let answer = try JSON.parse(#"{"workflow_runs":[{"id":30,"html_url":"u30"},{"id":10,"html_url":"u10"},{"id":20,"html_url":"u20"}]}"#)
                #expect(Fleet.Application.Sweep.Going.earlier(answer, before: 20) == ["u10"])
                #expect(Fleet.Application.Sweep.Going.earlier(try JSON.parse("{}"), before: 20).isEmpty)
            }

            @Test
            func `a run of named repositories or of a list holds up no sweep of the fleet`() throws {
                let answer = try JSON.parse(
                    #"{"workflow_runs":[{"id":4,"html_url":"u4","display_title":"sweep-linux of the list 0a1b"},{"id":3,"html_url":"u3","display_title":"sweep-linux of named repositories"},{"id":2,"html_url":"u2","display_title":"sweep-linux"}]}"#
                )
                #expect(Fleet.Application.Sweep.Going.earlier(answer) == ["u2"])
            }

            #if !os(Windows)
                @Test(.hang)
                func `a sweep of census waits for an earlier run of its workflow, and any other goes on`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write(#"{"workflow_runs":[{"id":3,"html_url":"u3"},{"id":9,"html_url":"u9"}]}"#, to: "runs")
                    try stage.write(#"{"workflow_runs":[{"id":4,"html_url":"u4"}]}"#, to: "unread")
                    try stage.tool(
                        "gh",
                        "case \"$*\" in *=queued*|*=waiting*) cat '\(stage.root)/runs';; *=pending*) cat '\(stage.root)/unread'; exit 1;; *) echo none;; esac"
                    )
                    let options = ["sweep", "going", "--workflow", "sweep-linux", "--before", "9", "--repository", "o/n"]
                    let held = try await stage.run(options + ["--census", "true"])
                    #expect(held.out == "An earlier sweep-linux is still going: u3. The next run of census that reads a moved head starts this sweep again.\nstart=false\n")
                    #expect(
                        try stage.calls == Fleet.Application.Sweep.Start.states.map { "gh api repos/o/n/actions/workflows/sweep-linux.yml/runs?status=\($0)&per_page=100" }
                    )
                    #expect(try await stage.run(options).out == "start=true\n")
                    for expected in ["start=true\n", "start=true\nstart=true\n"] {
                        #expect(try await stage.run(options + ["--output", "out"]).out.isEmpty)
                        #expect(try stage.text("out") == expected)
                    }
                    #expect(try await stage.run(options + ["--output", "."], exit: 2).err.hasPrefix("rule codes sweep going: "))
                    #expect(try stage.calls.count == 5)
                }
            #endif
        }
    }
#endif
