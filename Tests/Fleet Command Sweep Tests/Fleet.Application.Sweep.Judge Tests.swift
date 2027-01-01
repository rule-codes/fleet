#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Judge {
        @Suite(.hang) struct Test {
            static let failing = #"{"name":"must-fail","state":"red","detail":"a test failed"}"#

            static func run(
                _ stage: Fleet.Application.Stage,
                _ options: Swift.String...,
                exit code: Swift.Int32,
                environment: [Swift.String: Swift.String] = [:]
            ) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(["sweep", "judge", "--check"] + options, exit: code, environment: ["GITHUB_STEP_SUMMARY": ""].merging(environment) { $1 })
            }

            @Test
            func `the package that must fail measured when it failed for its stated reason, also when only a log names it`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(Self.failing + "\n", to: "work/results.jsonl")
                try stage.write("the package that must fail", to: "work/logs/folder/deeper.log")
                let other = "linux: it is red for another reason: red a test failed\n"
                #expect(try await Self.run(stage, "linux", exit: 1).out == other + "reason=it is red for another reason: red a test failed\n")
                for folder in ["logs", "composed/logs", "checklogs", "reportlogs", "lintlogs"] {
                    try stage.write("expected: the package that must fail", to: "work/\(folder)/a.log")
                    #expect(try await Self.run(stage, "linux", exit: 0).out == "linux: it fails for its stated reason: a test failed\n")
                    try stage.write("", to: "work/\(folder)/a.log")
                }
            }

            @Test
            func `an interface is judged by the log of the package that must not build`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(#"{"name":"must-not-build","state":"notbuilt","detail":"no"}"# + "\n", to: "work/interface-1.jsonl")
                #expect(try await Self.run(stage, "interface", exit: 1).out.hasPrefix("interface: it is refused for another reason: notbuilt no\n"))
                try stage.write("error: the package that must fail", to: "work/reportlogs/must-not-build.interface.txt")
                #expect(try await Self.run(stage, "interface", exit: 0).out == "interface: it fails for its stated reason: no\n")
            }

            @Test
            func `why a run did not measure goes to the outputs on one line, and no check or no output is an error`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(#"{"name":"must-fail","state":"green","detail":"one\ntwo"}"# + "\n", to: "work/results.jsonl")
                #expect(try await Self.run(stage, "linux", exit: 1, environment: ["GITHUB_OUTPUT": "\(stage.root)/out"]).out.hasPrefix("linux: it is not red: green one\ntwo\n"))
                #expect(try stage.text("out") == "reason=it is not red: green one two\n")
                #expect(try await Self.run(stage, "linux", exit: 1, environment: ["GITHUB_OUTPUT": stage.root]).err.hasPrefix("rule codes sweep judge: "))
                try stage.write("no line", to: "work/results.jsonl")
                #expect(try await Self.run(stage, "linux", exit: 1).out.hasPrefix("linux: what was measured cannot be read: a line of work/results.jsonl is not JSON: "))
                #expect(try await stage.run("sweep", "judge", exit: 2).err == "rule codes sweep judge: --check names no check\n")
            }

            @Test
            func `a sweep measured when one package is green or red, and the packages that did not run are counted by cause`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(#"{"parts":[{"id":"p1","members":["a","b"],"tested":["a","b"]}]}"#, to: "work/plan.json")
                try stage.write(#"{"name":"a","state":"notrun","detail":"no runner: x"}"# + "\n", to: "work/results-1.jsonl")
                try stage.write(#"{"name":"b","state":"green"}"# + "\n", to: "work/results-1.json")
                try stage.write(#"{"name":"b","state":"green"}"# + "\n", to: "work/other-1.jsonl")
                let head = " packages of the linux sweep did not run.\n\n| packages | cause | which |\n|---:|---|---|\n"
                let lost = "2 of the 2" + head + "| 1 | its part (p1) ended without a result | b |\n| 1 | no runner | a |\n"
                let none = "linux: the sweep gave no green and no red: 2 results\n"
                #expect(try await Self.run(stage, "linux", "--measured", exit: 1).out == lost + none + "reason=the sweep gave no green and no red: 2 results\n")
                try stage.write(#"{"name":"b","state":"green"}"# + "\n", to: "work/results-2.jsonl")
                let one = "1 of the 2" + head + "| 1 | no runner | a |\n"
                for expected in [one, one + one] {
                    let ended = try await Self.run(stage, "linux", "--measured", exit: 0, environment: ["GITHUB_STEP_SUMMARY": "summary.md"])
                    #expect(ended.out == one + "linux: the sweep measured: 2 results\n")
                    #expect(try stage.text("summary.md") == expected)
                }
                try stage.write(#"{"parts":[]}"#, to: "empty/plan.json")
                #expect(try await Self.run(stage, "linux", "--measured", "--work", "empty", exit: 0).out.hasSuffix("linux: the sweep measured: 0 results\n"))
            }
        }
    }
#endif
