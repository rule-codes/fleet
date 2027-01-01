#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import NIST_FIPS_180
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Compare {
        @Suite(.hang) struct Test {
            static let list = """
                [{"name": "rule-codes/json", "sha": "1111111111111111111111111111111111111111", "role": "row"},
                 {"name": "rule-codes/text", "sha": "%", "role": "released"}]
                """

            private static func stage(after state: Swift.String) throws -> (stage: Fleet.Application.Stage, before: Swift.String, after: Swift.String) {
                let stage = try Fleet.Application.Stage()
                var digests: [Swift.String] = []
                for digit in ["2", "3"] {
                    let list = try Sweep::Sweep.List(parsing: Self.list.replacing("%", with: Swift.String(repeating: digit, count: 40)))
                    try stage.write(list.text, to: "sweeps/lists/\(list.digest.hex).json")
                    digests.append(list.digest.hex)
                }
                for (digest, state) in zip(digests, ["green", state]) {
                    let result =
                        #"{"name": "json", "owner": "rule-codes", "sha": "1111111111111111111111111111111111111111", "state": "\#(state)", "detail": "it ran", "part": "probe-1", "tests": 2, "passed": 2}"#
                    try stage.write(#"{"list": "\#(digest)", "results": [\#(result)]}"#, to: "sweeps/records/linux-probe/\(digest.prefix(8)).json")
                }
                try stage.write(#"{"list": "other", "results": []}"#, to: "sweeps/records/linux-probe/other.json")
                try stage.write(#"{"list": "other", "note": "\#(digests[0])"}"#, to: "sweeps/records/linux-probe/note.json")
                try stage.write(#"{"list": "\#(digests[0])"}"#, to: "sweeps/records/linux-probe/bare.json")
                try stage.write("no record", to: "sweeps/records/linux-probe/README.md")
                return (stage, digests[0], digests[1])
            }

            private func file(_ digit: Swift.String) -> Swift.String { Swift.String(repeating: digit, count: 12) }

            @Test func `a dependent whose tests pass before and after passes`() async throws {
                let (stage, before, after) = try Self.stage(after: "green")
                let ended = try await stage.run("sweep", "compare", before, after, "--platform", "linux", "--sweeps", "sweeps")
                #expect(ended.out == "rule-codes/json: passed\npassed, 1 dependents, in comparisons/text-\(file("2"))-\(file("3")).json\n")
                #expect(try stage.text("sweeps/comparisons/text-\(file("2"))-\(file("3")).json").hasPrefix(#"{"passed":true,"name":"text","owner":"rule-codes","#))
            }

            @Test func `a dependent whose tests fail only after the change is broken, and a platform without records proves nothing`() async throws {
                let (stage, before, after) = try Self.stage(after: "red")
                let broken = try await stage.run("sweep", "compare", before, after, "--platform", "linux", "--sweeps", "sweeps", exit: 1)
                #expect(broken.out.hasPrefix("rule-codes/json: broken (linux: it ran)"))
                #expect(broken.out.contains("\nnot passed, 1 dependents, in "))
                let unchecked = try await stage.run("sweep", "compare", before, after, "--platform", "macos", "--sweeps", "sweeps", exit: 1)
                #expect(unchecked.out.hasPrefix("rule-codes/json: unchecked (macos: no result before the change)"))
            }

            @Test func `two repositories that changed together are judged as one, and each answer names both`() async throws {
                let (stage, _, _) = try Self.stage(after: "green")
                var digests: [Swift.String] = []
                for digit in ["2", "3"] {
                    let row = #", {"name": "rule-works/web", "sha": "\#(Swift.String(repeating: digit, count: 40))", "role": "released"}]"#
                    let list = try Sweep::Sweep.List(parsing: Self.list.replacing("%", with: Swift.String(repeating: digit, count: 40)).dropLast() + row)
                    try stage.write(list.text, to: "sweeps/lists/\(list.digest.hex).json")
                    try stage.write(#"{"list": "\#(list.digest.hex)", "results": []}"#, to: "sweeps/records/linux-probe/two-\(digit).json")
                    digests.append(list.digest.hex)
                }
                let ended = try await stage.run("sweep", "compare", digests[0], digests[1], "--platform", "linux", "--sweeps", "sweeps", exit: 1)
                let files = ["text", "web"].map { "comparisons/\($0)-\(file("2"))-\(file("3")).json" }
                #expect(ended.out.hasPrefix("rule-codes/json: unchecked (linux: no result before the change)\nnot passed, 1 dependents, in "))
                for file in files {
                    #expect(ended.out.contains(file))
                    let together = try JSON.parse(stage.text("sweeps/\(file)"))["together"].array ?? []
                    #expect(together.map { Swift.String($0["repository"]) }.sorted() == ["rule-codes/text", "rule-works/web"])
                }
            }

            @Test func `a record that is not JSON stops the comparison and is named`() async throws {
                let (stage, before, after) = try Self.stage(after: "green")
                try stage.write("{\(before)", to: "sweeps/records/linux-probe/torn.json")
                let ended = try await stage.run("sweep", "compare", before, after, "--platform", "linux", "--sweeps", "sweeps", exit: 2)
                #expect(ended.err.contains("the record torn.json cannot be read"))
            }
        }
    }
#endif
