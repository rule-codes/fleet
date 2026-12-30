#if Command
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Sweep

    extension Fleet.Sweep.Harness.Record {
        @Suite struct Test {
            static func record() throws -> JSON {
                let lines = try [
                    #"{"name":"b","verdict":"kept","reason":"proven","before":3,"after":1}"#,
                    #"{"name":"a","verdict":"unchanged","reason":"","before":0,"after":0}"#,
                    #"{"name":"c","verdict":"discarded","reason":"tests fail","before":2,"after":2}"#,
                ].map(JSON.parse)
                let pushed = try [#"{"name":"b","owner":"o","outcome":"pushed","commit":"abc","reason":"main stands"}"#].map(JSON.parse)
                return Fleet.Sweep.Harness.Record.json(lines: lines, pushed: pushed, tool: "fix", started: "2026-12-21T01:00:00Z", rule: "r", run: "u/1")
            }

            @Test
            func `the record counts the verdicts and pushes and sorts by name`() throws {
                let record = try Self.record()
                let totals = record["totals"]
                #expect(Swift.Int(totals["repositories"]) == 3)
                #expect(Swift.Int(totals["kept"]) == 1)
                #expect(Swift.Int(totals["pushed"]) == 1)
                #expect(Swift.Int(totals["left"]) == 0)
                #expect(Swift.Int(totals["discarded"]) == 1)
                #expect(Swift.Int(totals["unchanged"]) == 1)
                #expect(Swift.Int(totals["before"]) == 5)
                #expect(Swift.Int(totals["after"]) == 3)
                #expect(record["repositories"].array?.map { Swift.String($0["name"]) } == ["a", "b", "c"])
                #expect(Swift.String(record["repositories"][1]["push"]["commit"]) == "abc")
                #expect(Swift.String(record["tool"]) == "fix")
            }

            @Test
            func `the summary names each repository that changed`() throws {
                let summary = Fleet.Sweep.Harness.Record.summary(try Self.record())
                #expect(summary.contains("3 repositories: 1 kept (1 pushed, 0 left), 1 discarded, 1 unchanged; findings 5 → 3"))
                #expect(summary.contains("- kept b: 3 → 1 (proven); pushed: main stands"))
                #expect(summary.contains("- discarded c: 2 → 2 (tests fail)\n"))
                #expect(!summary.contains(" a:"))
            }

            @Test
            func `lines without numbers count none, and a sum past the largest number stays the largest`() throws {
                let lines = try [
                    #"{"name":"a","verdict":"kept","before":9223372036854775807,"after":1}"#, #"{"name":"b","verdict":"discarded","before":9223372036854775807}"#, "3",
                ].map(JSON.parse)
                let pushed = try [#"{"outcome":"left","reason":"why"}"#].map(JSON.parse)
                let record = Fleet.Sweep.Harness.Record.json(lines: lines, pushed: pushed, tool: "fix", started: "", rule: "", run: "")
                #expect(Swift.Int(record["totals"]["before"]) == .max)
                #expect(Swift.Int(record["totals"]["after"]) == 1)
                #expect(record["repositories"][0].serialize() == #"{"push":{"outcome":"left","commit":null,"reason":"why"}}"#)
                #expect(Fleet.Sweep.Harness.Record.summary(record).contains("- discarded b: 9223372036854775807 → 0 ()\n"))
            }

            @Test
            func `a record without anything has a summary of nothing`() {
                #expect(
                    Fleet.Sweep.Harness.Record.summary(.null)
                        == "## harness: \n0 repositories: 0 kept (0 pushed, 0 left), 0 discarded, 0 unchanged; findings 0 → 0\n\n"
                )
                #expect(Fleet.Sweep.Harness.Record.summary(.object([("repositories", .array([.object([("name", .string("a"))])]))])).hasSuffix("-  a: 0 → 0 ()\n"))
            }
        }
    }
#endif
