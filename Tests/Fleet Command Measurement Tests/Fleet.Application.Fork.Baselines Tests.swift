#if Command
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Fork.Baselines {
        @Suite(.instance) struct Test {
            @Test
            func `only a fork of rule-forks that is not archived and states its baseline is measured`() throws {
                let placement = try JSON.parse(
                    #"{"placement":[{"repository":"rule-forks/a","class":"fork","baseline":"1"},"#
                        + #"{"repository":"rule-forks/b","class":"fork","archived":true,"baseline":"2"},"#
                        + #"{"repository":"rule-forks/c","class":"fork","baseline":null},"#
                        + #"{"repository":"other/d","class":"fork","baseline":"4"}]}"#
                )
                #expect(Fleet.Application.Fork.Baselines.rows(placement) == [.init(name: "a", baseline: "1")])
                #expect(Fleet.Application.Fork.Baselines.rows(try JSON.parse("{}")).isEmpty)
            }

            @Test
            func `a fork marked at its baseline is left out, and the rest start in runs of a bounded size`() {
                let rows = (0..<25).map { Fleet.Application.Fork.Baselines.Row(name: "r\($0)", baseline: "c\($0)") }
                let runs = Fleet.Application.Fork.Baselines.runs(rows) { name in name == "r0" ? "c0" : name == "r1" ? "old" : nil }
                #expect(runs.map(\.count) == [11, 11, 2])
                #expect(runs.first?.first?.name == "r1")
            }

            @Test
            func `a run names the forks and each at its baseline`() {
                let inputs = Fleet.Application.Fork.Baselines.inputs([.init(name: "a", baseline: "1"), .init(name: "b", baseline: "2")])
                #expect(inputs == ["-f", "inputs[only]=a b", "-f", "inputs[at]=a@1 b@2"])
            }

            #if !os(Windows)
                static let placement = """
                    {"placement": [
                      {"repository": "rule-forks/a", "class": "fork", "baseline": "1"}, {"repository": "rule-forks/b", "class": "fork", "baseline": "2"},
                      {"repository": "rule-forks/c", "class": "fork", "baseline": "3"}, {"repository": "rule-forks/d", "class": "fork", "baseline": ""},
                      {"repository": "rule-codes/e", "class": "atom", "baseline": "5"}
                    ]}
                    """

                @Test(.hang)
                func `a run is started for the forks not measured at their baseline, and each gets its mark`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("gh", "")
                    try stage.write(Self.placement, to: "work/placement.json")
                    try stage.write("1\n", to: "work/measured/a")
                    try stage.write("old\n", to: "work/measured/b")
                    let ended = try await stage.run("fork", "baselines")
                    #expect(ended.out == "3 forks state a baseline; 2 are not yet measured there\nstarted sweep-linux-release for b c\n")
                    let start = "gh api -X POST repos/rule-codes/.github/actions/workflows/sweep-linux-release.yml/dispatches -f ref=main"
                    #expect(try stage.calls == ["\(start) -f inputs[only]=b c -f inputs[at]=b@2 c@3"])
                    #expect(try ["a", "b", "c"].map { try stage.text("work/measured/\($0)") } == ["1\n", "2\n", "3\n"])
                    #expect(try await stage.run("fork", "baselines").out == "3 forks state a baseline; 0 are not yet measured there\n")
                    #expect(try stage.calls.count == 1)
                }

                @Test(.hang)
                func `a run that cannot be started leaves no mark and ends with the status 2, after the runs behind it`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("gh", "case \"$*\" in *r0@*) exit 1;; esac")
                    let rows = (0..<12).map { #"{"repository": "rule-forks/r\#($0)", "class": "fork", "baseline": "c"}"# }.joined(separator: ",")
                    try stage.write(#"{"placement": [\#(rows)]}"#, to: "placement.json")
                    let ended = try await stage.run(
                        "fork",
                        "baselines",
                        "--placement",
                        "placement.json",
                        "--marks",
                        "marks",
                        "--repository",
                        "o/n",
                        "--ref",
                        "b",
                        "--workflow",
                        "w",
                        exit: 2
                    )
                    #expect(ended.err == "rule codes fork baselines: w could not be started\n")
                    #expect(ended.out.hasSuffix("\nstarted w for r11\n"))
                    #expect(try !stage.exists("marks/r0"))
                    #expect(try stage.text("marks/r11") == "c\n")
                    #expect(try stage.calls.last?.hasPrefix("gh api -X POST repos/o/n/actions/workflows/w.yml/dispatches -f ref=b ") == true)
                }

                @Test(.hang)
                func `a placement that cannot be read ends with the status 2`() async throws {
                    let ended = try await Fleet.Application.Stage().run("fork", "baselines", exit: 2)
                    #expect(ended.err.hasPrefix("rule codes fork baselines: "))
                    #expect(ended.err.contains("work/placement.json"))
                }
            #endif
        }
    }
#endif
