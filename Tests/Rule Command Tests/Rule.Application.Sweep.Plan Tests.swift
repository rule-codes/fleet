#if Command
    import Command
    import File_System
    import JSON
    import Rule
    import Rule_Composition
    import Rule_Sweep
    import Testing

    @testable import Rule_Command

    extension Rule.Application.Sweep.Plan {
        @Suite struct Test {
            @Test
            func `a part tests no more repositories than most, also where its files leave room, and every one is tested once`() {
                let names = ["a", "b", "c", "d", "e"]
                let nodes = names.map { Rule.Composition.Plan.Node(name: $0, kind: .atom, files: 1, dependencies: []) }
                let plan = Rule.Composition.Plan(nodes: nodes, budget: 16000, most: 2, prefix: "macos")
                #expect(plan.parts.map(\.tested.count) == [2, 2, 1])
                #expect(plan.parts.flatMap(\.tested).sorted() == names)
            }

            @Test
            func `a macOS part has a limit on the repositories it tests, and a Linux part has none`() {
                #expect(Rule.Application.Sweep.Plan.most(for: "macos") == 100)
                #expect(Rule.Application.Sweep.Plan.most(for: "linux") == .max)
            }

            @Test(.timeLimit(.minutes(5)))
            func `a tested file that names no repository plans no part, and choose writes it with the lint id read from work`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-plan-tests", key: "", suffix: "")
                let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-plan-"))"
                try Rule.Application.Compose.make(work)
                defer { Rule.Application.Sweep.remove(work) }
                try Rule.Application.Compose.write("[]\n", at: "\(work)/heads.json")
                try Rule.Application.Compose.write("lint:1\n", at: "\(work)/lintid")
                var choose = Rule.Application.Sweep.Choose(work: work, only: [""], output: true)
                try await choose.run()
                #expect(choose.lintID == "lint:1")
                let tested = try Rule.Composition.text(at: try Rule.Application.Compose.path("\(work)/tested.txt"))
                #expect(tested.split(whereSeparator: \.isWhitespace).isEmpty)
                var plan = Rule.Application.Sweep.Plan(graph: "\(work)/graph.json", only: [""])
                plan.tested = "\(work)/tested.txt"
                plan.into = "\(work)/plan.json"
                try await plan.run()
                let written = try Rule.Composition.text(at: try Rule.Application.Compose.path("\(work)/plan.json"))
                let parsed = try JSON.parse(written)
                #expect(Rule.Composition.Plan(json: parsed).parts.isEmpty)
            }

            @Test(.timeLimit(.minutes(5)))
            func `a tested file that names no package gives the daily sweep no group and no result`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-groups-tests", key: "", suffix: "")
                let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-groups-"))"
                try Rule.Application.Compose.make(work)
                defer { Rule.Application.Sweep.remove(work) }
                try Rule.Application.Compose.write("\n", at: "\(work)/tested.txt")
                try Rule.Application.Compose.write("stale\n", at: "\(work)/results.jsonl")
                var groups = Rule.Application.Sweep.Groups(graph: "\(work)/graph.json", only: [""])
                groups.tested = "\(work)/tested.txt"
                groups.results = "\(work)/results.jsonl"
                groups.into = "\(work)/plan.json"
                try await groups.run()
                let written = try Rule.Composition.text(at: try Rule.Application.Compose.path("\(work)/plan.json"))
                #expect(Rule.Composition.Plan(json: try JSON.parse(written)).parts.isEmpty)
                #expect(try Rule.Composition.text(at: try Rule.Application.Compose.path("\(work)/results.jsonl")).isEmpty)
            }

            #if !os(Windows)
                static let graph = """
                    [{"name": "app", "class": "composition", "files": 5, "deps": ["core"]}, {"name": "core", "class": "atom", "files": 3},
                     {"name": "phone", "class": "atom", "files": 2, "platforms": "ios"}]
                    """

                static func stage() throws -> Rule.Application.Stage {
                    let stage = try Rule.Application.Stage()
                    try stage.write(graph, to: "work/graph.json")
                    return stage
                }

                @Test(.timeLimit(.minutes(5)))
                func `the parts are printed, or only their ids, and those of a repository owed come first`() async throws {
                    let stage = try Self.stage()
                    let printed = try await stage.run("sweep", "plan", "--most", "1")
                    let plan = Rule.Composition.Plan(json: try JSON.parse(printed.out))
                    #expect(plan.parts.map(\.id) == ["linux-1", "linux-2", "linux-3"])
                    #expect(plan.parts.flatMap(\.tested).sorted() == ["app", "core", "phone"])
                    #expect(printed.err.split(separator: "\n").count == 3)
                    let app = try #require(plan.parts.first { $0.tested == ["app"] })
                    #expect(printed.err.contains("\(app.id): tests 1, members 2, 18 files\n"))
                    #expect(try await stage.run("sweep", "plan", "--ids").out == #"["linux-1","linux-2"]"# + "\n")
                    try stage.write("app\n", to: "work/owed.txt")
                    let owed = try await stage.run("sweep", "plan", "--ids", "--most", "1")
                    #expect(owed.out.hasPrefix(#"["\#(app.id)","#))
                    #expect(try await stage.run("sweep", "plan", "--only", "core", "--ids", "--platform", "macos").out == #"["macos-1"]"# + "\n")
                }

                @Test(.timeLimit(.minutes(5)))
                func `the parts go to a file with the reused repositories beside them, and their ids to the output`() async throws {
                    let stage = try Self.stage()
                    try stage.write("core\n", to: "tested.txt")
                    try stage.write(#"{"name": "phone", "state": "green"}"# + "\n", to: "reused.jsonl")
                    let ended = try await stage.run(
                        "sweep",
                        "plan",
                        "--tested",
                        "tested.txt",
                        "--reused",
                        "reused.jsonl",
                        "--into",
                        "plan.json",
                        "--output",
                        environment: ["GITHUB_OUTPUT": "\(stage.root)/output"]
                    )
                    #expect(ended.out == "parts=[\"linux-1\"]\nlinux-1: tests 1, members 1, 8 files\n")
                    #expect(try stage.text("output") == "parts=[\"linux-1\"]\n")
                    let written = Rule.Composition.Plan(json: try JSON.parse(try stage.text("plan.json")))
                    #expect(written.parts.map(\.id) == ["linux-1", "linux-reused"])
                    #expect(written.parts.map(\.tested) == [["core"], ["phone"]])
                    #expect(try await stage.run("sweep", "plan", "--output").out.hasPrefix("parts=[\"linux-1\",\"linux-2\"]\nlinux-1: "))
                    _ = try await stage.run("sweep", "plan", "--into", "plain.json")
                    #expect(Rule.Composition.Plan(json: try JSON.parse(try stage.text("plain.json"))).parts.map(\.id) == ["linux-1", "linux-2"])
                }

                @Test
                func `each command takes its files and numbers`() throws {
                    let options = ["--graph", "g", "--budget", "7", "--most", "3", "--owed", "o"]
                    let plan = try Command.parse(Rule.Application.Sweep.Plan.self, from: options, initial: .init())
                    #expect([plan.graph, plan.owed] == ["g", "o"] && [plan.budget, plan.most] == [7, 3])
                    let groups = try Command.parse(Rule.Application.Sweep.Groups.self, from: options + ["--heads", "h"], initial: .init())
                    #expect([groups.graph, groups.owed, groups.heads] == ["g", "o", "h"] && [groups.budget, groups.most] == [7, 3])
                }

                @Test(.timeLimit(.minutes(5)))
                func `the rows of a list are planned, and a file of names takes their place`() async throws {
                    let stage = try Self.stage()
                    let sha = Swift.String(repeating: "a", count: 40)
                    try stage.write(#"[{"name": "core", "sha": "\#(sha)", "role": "row"}, {"name": "app", "sha": "\#(sha)", "role": "outside"}]"#, to: "work/list.json")
                    try stage.write("app\n", to: "tested.txt")
                    #expect(try await stage.run("sweep", "plan").err == "linux-1: tests 1, members 1, 8 files\n")
                    #expect(try await stage.run("sweep", "plan", "--tested", "tested.txt").err == "linux-1: tests 1, members 2, 18 files\n")
                    #expect(try await stage.run("sweep", "groups").err == "windows-01: builds 1, fetches 1, 3 files\n")
                    #expect(try await stage.run("sweep", "groups", "--tested", "tested.txt").err == "windows-01: builds 1, fetches 2, 8 files\n")
                }

                @Test(.timeLimit(.minutes(5)))
                func `a graph that cannot be read ends with the status 2`() async throws {
                    let stage = try Rule.Application.Stage()
                    #expect(try await stage.run("sweep", "plan", exit: 2).err.hasPrefix("rule codes sweep plan: "))
                    #expect(try await stage.run("sweep", "groups", exit: 2).err.hasPrefix("rule codes sweep groups: "))
                }

                @Test(.timeLimit(.minutes(5)))
                func `the groups are printed with their owners, or only their ids, without the part of the excepted`() async throws {
                    let stage = try Self.stage()
                    let printed = try await stage.run("sweep", "groups")
                    #expect(printed.err == "windows-01: builds 2, fetches 2, 11 files\nexcepted: builds 1, fetches 0, 0 files\n")
                    let plan = try JSON.parse(printed.out)
                    #expect(Rule.Composition.Plan(json: plan).parts.map(\.id) == ["windows-01", "excepted"])
                    #expect(plan["excepted"].array?.map { Swift.String($0["name"]) } == ["phone"])
                    #expect(try await stage.run("sweep", "groups", "--ids", "--budget", "1", "--most", "2").out == #"["windows-01","windows-02"]"# + "\n")
                    #expect(try await stage.run("sweep", "groups", "--ids", "--only", "phone").out == "[]\n")
                    #expect(try await stage.run("sweep", "groups", "--ids", "--budget", "\(Swift.Int.max)").out == #"["windows-01"]"# + "\n")
                    try stage.write(#"[{"name": "app", "sha": "1", "owner": "rule-works"}]"#, to: "work/heads.json")
                    #expect(try await stage.run("sweep", "groups").out.contains("rule-works"))
                }

                @Test(.timeLimit(.minutes(5)))
                func `each excepted package gets a result line, for several devices in a folder of each`() async throws {
                    let stage = try Self.stage()
                    let sha = Swift.String(repeating: "a", count: 40)
                    try stage.write(#"[{"name": "phone", "sha": "\#(sha)", "owner": "rule-works"}, {"name": "core", "sha": "\#(sha)"}]"#, to: "work/heads.json")
                    try stage.write(#"{"name": "app"}"# + "\n", to: "reused.jsonl")
                    let ended = try await stage.run(
                        "sweep",
                        "groups",
                        "--results",
                        "results.jsonl",
                        "--reused",
                        "reused.jsonl",
                        "--into",
                        "plan.json",
                        "--output",
                        environment: ["GITHUB_OUTPUT": "\(stage.root)/output"]
                    )
                    #expect(ended.out == "parts=[\"windows-01\"]\n")
                    let lines = try stage.text("results.jsonl").split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                    #expect(lines.map { Swift.String($0["name"]) } == ["phone"])
                    #expect(lines.map { Swift.String($0["owner"]) } == ["rule-works"])
                    #expect(lines.map { Swift.String($0["sha"]) } == [sha])
                    #expect(lines.map { Swift.String($0["state"]) } == ["offplatform"])
                    let plan = try JSON.parse(try stage.text("plan.json"))
                    #expect(Rule.Composition.Plan(json: plan).parts.map(\.id) == ["windows-01", "excepted", "windows-reused"])
                    #expect(Rule.Composition.Plan(json: plan).parts.last?.tested == ["app"])
                    #expect(plan["excepted"].array?.count == 1)

                    try stage.write(#"[{"name": "core", "class": "atom", "files": 3, "platforms": "linux"}]"#, to: "work/graph.json")
                    _ = try await stage.run("sweep", "groups", "--platform", "ios,tvos", "--results", "made/results.jsonl")
                    for device in ["ios", "tvos"] {
                        let line = try JSON.parse(try stage.text("made/\(device)/results.jsonl"))
                        #expect(Swift.String(line["name"]) == "core")
                        #expect(Swift.String(line["owner"]) == "rule-codes")
                    }
                    #expect(try stage.text("made/results.jsonl").isEmpty)
                }

                @Test
                func `an excepted package that the heads do not hold is one of rule-codes without a commit`() throws {
                    let line = try #require(Rule.Application.Sweep.Groups.lines([.init(name: "gone", detail: "d")], on: "windows", heads: [:]).first)
                    #expect(Swift.String(try JSON.parse(line)["owner"]) == "rule-codes")
                    #expect(Swift.String(try JSON.parse(line)["detail"]) == "d")
                    #expect(line.hasSuffix("\n"))
                }

                @Test(.timeLimit(.minutes(5)))
                func `a file of names adds to those named, and the groups hold no other`() async throws {
                    let stage = try Self.stage()
                    try stage.write("core\n", to: "tested.txt")
                    #expect(try await stage.run("sweep", "groups", "--tested", "tested.txt").err == "windows-01: builds 1, fetches 1, 3 files\n")
                    #expect(try await stage.run("sweep", "groups", "--tested", "tested.txt", "--only", "app").err == "windows-01: builds 2, fetches 2, 11 files\n")
                }
            #endif
        }
    }
#endif
