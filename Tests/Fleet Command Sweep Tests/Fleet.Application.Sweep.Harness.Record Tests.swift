#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Harness.Record {
        @Suite struct Test {
            @Test
            func `the harness record is named by tool, start and run`() {
                let name = Fleet.Application.Sweep.Harness.Record.name(tool: "fix", started: "2026-12-21T01:02:03Z", run: "https://github.com/o/r/actions/runs/42")
                #expect(name == "harness-fix-2026-12-21T010203Z-42.json")
                #expect(Fleet.Application.Sweep.Harness.Record.name(tool: "fix", started: "", run: "") == "harness-fix--.json")
            }

            #if !os(Windows)
                @Test(.hang)
                func `the record joins the results of the parts with their pushes, and its summary is added to the step's`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write(#"{"name": "b", "verdict": "kept", "before": 3, "after": 1, "reason": "built"}"# + "\n", to: "work/harness-2.jsonl")
                    try stage.write(#"{"name": "a", "verdict": "unchanged", "before": 1, "after": 1}"# + "\n", to: "work/harness-1.jsonl")
                    try stage.write(#"{"name": "z"}"# + "\n", to: "work/other-1.jsonl")
                    try stage.write("no JSON", to: "work/harness-1.txt")
                    try stage.write(#"{"name": "b", "outcome": "pushed", "commit": "c", "reason": "pushed to main"}"# + "\n", to: "work/pushed.jsonl")
                    try stage.write("earlier\n", to: "summary.md")
                    let arguments = [
                        "sweep", "harness-record", "--work", "\(stage.root)/work", "--tool", "fix", "--started", "2026-12-21T01:02:03Z", "--rule", "r", "--run", "o/r/42", "--into",
                        "\(stage.root)/records",
                    ]
                    let file = "records/harness-fix-2026-12-21T010203Z-42.json"
                    let totals = #"{"repositories":2,"kept":1,"pushed":1,"left":0,"discarded":0,"unchanged":1,"before":4,"after":2}"#
                    #expect(try await stage.run(arguments, environment: ["GITHUB_STEP_SUMMARY": ""]).out == "\(stage.root)/\(file)\n\(totals)\n")
                    #expect(try stage.text("summary.md") == "earlier\n")
                    let record = try stage.text("\(file)")
                    #expect(record.hasPrefix(#"{"tool":"fix","started":"2026-12-21T01:02:03Z","rule":"r","run":"o/r/42","totals":{"# + totals.dropFirst()))
                    #expect(record.contains(#""repositories":[{"name":"a","#) && record.hasSuffix("\n"))
                    for (name, before) in [("summary.md", "earlier\n"), ("new.md", "")] {
                        _ = try await stage.run(arguments, environment: ["GITHUB_STEP_SUMMARY": "\(stage.root)/\(name)"])
                        #expect(try stage.text("\(name)").hasPrefix("\(before)## harness: fix\n2 repositories: 1 kept (1 pushed, 0 left)"))
                    }
                    let ended = try await stage.run(["sweep", "harness-record", "--work", "\(stage.root)/gone"], exit: 2)
                    #expect(ended.err.hasPrefix("rule codes sweep harness-record: ") && ended.err.contains("gone"))
                }
            #endif
        }
    }
#endif
