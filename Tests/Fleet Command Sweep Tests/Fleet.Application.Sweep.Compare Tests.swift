#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import NIST_FIPS_180
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Compare {
        @Suite(.instance, .hang) struct Test {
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
                #expect(unchecked.out.hasPrefix("rule-codes/json: unchecked (macos: no result after the change)"))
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
                let left = ": 0 of 1 passed\n  rule-codes/json: unchecked (linux: no result after the change)\n"
                #expect(ended.out.hasPrefix("rule-codes/text \(file("3"))\(left)rule-works/web \(file("3"))\(left)not passed, 1 dependents, in "))
                for file in files {
                    #expect(ended.out.contains(file))
                    let together = try JSON.parse(stage.text("sweeps/\(file)"))["together"].array ?? []
                    #expect(together.map { Swift.String($0["repository"]) }.sorted() == ["rule-codes/text", "rule-works/web"])
                }
            }

            @Test func `a dependent broken by one change of a group is looked for in a further list, and reopens that change alone`() async throws {
                let stage = try Fleet.Application.Stage()
                func commit(_ digit: Swift.String) -> Swift.String { Swift.String(repeating: digit, count: 40) }
                func list(text: Swift.String, web: Swift.String) throws -> Sweep::Sweep.List {
                    try .init(
                        parsing: #"""
                            [{"name": "rule-codes/json", "sha": "\#(commit("1"))", "role": "row"}, {"name": "rule-codes/text", "sha": "\#(commit(text))", "role": "outside"},
                             {"name": "rule-codes/web", "sha": "\#(commit(web))", "role": "outside"}]
                            """#
                    )
                }
                func record(_ digest: Swift.String, _ state: Swift.String) throws {
                    let result = #"{"name": "json", "owner": "rule-codes", "state": "\#(state)", "detail": "it ran", "part": "probe-1", "tests": 2, "passed": 2}"#
                    try stage.write(#"{"list": "\#(digest)", "results": [\#(result)]}"#, to: "sweeps/records/linux-probe/\(digest.prefix(8)).json")
                }
                let (before, after) = (try list(text: "2", web: "2"), try list(text: "3", web: "3"))
                for list in [before, after] { try stage.write(list.text, to: "sweeps/lists/\(list.digest.hex).json") }
                let moves = ["text", "web"].enumerated().map { index, name in
                    #"{"moves":[{"repository":"rule-codes/\#(name)","before":"\#(commit("2"))","after":"\#(commit("3"))","at":\#(index)}],"dependents":["json"]}"#
                }
                try stage.write(#"{"changes":[\#(moves.joined(separator: ","))]}"#, to: "sweeps/groups/\(before.digest.hex)-\(after.digest.hex).json")
                func compare(exit code: Swift.Int32) async throws -> [Swift.String] {
                    try await stage.run("sweep", "compare", before.digest.hex, after.digest.hex, "--platform", "linux", "--sweeps", "sweeps", exit: code)
                        .out.split(separator: "\n").map(Swift.String.init)
                }
                func outcomes() throws -> [Swift.String?] {
                    try ["text", "web"].map {
                        let answer = try JSON.parse(stage.text("sweeps/comparisons/\($0)-\(file("2"))-\(file("3")).json"))
                        #expect(answer["together"].array?.count == 2)
                        return answer["dependents"].array?.first.map { Swift.String($0["outcome"]) }
                    }
                }
                try record(after.digest.hex, "red")
                for state in ["green", "green"] {
                    let said = try await compare(exit: 1)
                    #expect(said.last == "lacking=linux")
                    #expect(try outcomes() == ["unchecked", "unchecked"])
                    let next = Swift.String(try #require(said.dropLast().last?.split(separator: "=").last))
                    #expect(try Sweep::Sweep.List(parsing: stage.text("sweeps/lists/\(next).json")).digest.hex == next)
                    try record(next, state)
                }
                let said = try await compare(exit: 1)
                #expect(said.last?.hasPrefix("not passed, 1 dependents, in comparisons/text-") == true)
                #expect(try outcomes() == ["passed", "broken"])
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
