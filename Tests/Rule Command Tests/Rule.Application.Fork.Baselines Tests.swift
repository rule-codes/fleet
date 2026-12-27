#if Command
    import JSON
    import Rule
    import Testing

    @testable import Rule_Command

    extension Rule.Application.Fork.Baselines {
        @Suite struct Test {
            @Test
            func `only a fork of rule-forks that is not archived and states its baseline is measured`() throws {
                let placement = try JSON.parse(
                    #"{"placement":[{"repository":"rule-forks/a","class":"fork","baseline":"1"},"#
                        + #"{"repository":"rule-forks/b","class":"fork","archived":true,"baseline":"2"},"#
                        + #"{"repository":"rule-forks/c","class":"fork","baseline":null},"#
                        + #"{"repository":"other/d","class":"fork","baseline":"4"}]}"#
                )
                #expect(Rule.Application.Fork.Baselines.rows(placement) == [.init(name: "a", baseline: "1")])
            }

            @Test
            func `a fork marked at its baseline is left out, and the rest start in runs of a bounded size`() {
                let rows = (0..<25).map { Rule.Application.Fork.Baselines.Row(name: "r\($0)", baseline: "c\($0)") }
                let runs = Rule.Application.Fork.Baselines.runs(rows) { name in name == "r0" ? "c0" : name == "r1" ? "old" : nil }
                #expect(runs.map(\.count) == [11, 11, 2])
                #expect(runs.first?.first?.name == "r1")
            }

            @Test
            func `a run names the forks and each at its baseline`() {
                let inputs = Rule.Application.Fork.Baselines.inputs([.init(name: "a", baseline: "1"), .init(name: "b", baseline: "2")])
                #expect(inputs == ["-f", "inputs[only]=a b", "-f", "inputs[at]=a@1 b@2"])
            }
        }
    }
#endif
