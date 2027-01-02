#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Command
    import File_System
    import Git
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Fleet_Test_Support
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Breaks {
        @Suite(.instance) struct Test {
            typealias Breaks = Fleet.Application.Sweep.Breaks
            typealias Broken = Fleet::Fleet.Sweep.Broken
            typealias Answer = (code: Swift.Int, out: Swift.String, err: Swift.String, late: Swift.Bool)

            static let place = #"{"state":"place","check":"break","place":"Kit.swift","digest":"1","list":"unnoticed","file":"Sources/Kit.swift","line":3,"code":"a < b","kind":"comparison"}"#

            static func scene(
                _ run: (_ scene: Fleet.Application.Sweep.Checks.Repositories, _ breaks: Breaks) async throws -> Swift.Void
            ) async throws {
                let scene = try await Fleet.Application.Sweep.Checks.Repositories()
                defer { scene.remove() }
                try await scene.prepare("break")
                try await run(scene, .init(work: scene.work, kept: "\(scene.work)/kept", fleet: "\(scene.work)/userfleet", rule: "rule"))
            }

            static func shards(_ scene: Fleet.Application.Sweep.Checks.Repositories) throws -> [[Swift.String]] {
                try JSON.parse(try scene.text("break.json"))["shards"].array?.map { $0.array?.map { Swift.String($0) } ?? [] } ?? []
            }

            static func measure(_ scene: Fleet.Application.Sweep.Checks.Repositories, _ breaks: Breaks, answering answers: [Answer]) async throws -> [[Swift.String]] {
                var asked: [[Swift.String]] = []
                var answers = answers[...]
                var breaks = breaks
                breaks.shard = 1
                try await breaks.measure { program, _, _ async throws(Fleet.Error) in
                    asked.append(program)
                    if let record = program.firstIndex(of: "--record").map({ program[$0 + 1] }) {
                        let held = try Fleet.Application.Sweep.lines(record)
                        try Fleet.Application.Compose.write(Breaks.lines(held + [.object([("break", .string("\(held.count)")), ("verdict", "noticed")])]), at: record)
                    }
                    return answers.popFirst() ?? (0, #"{"breaks":1,"places":0}"#, "", false)
                }
                return asked
            }

            static func kept(_ name: Swift.String, in scene: Fleet.Application.Sweep.Checks.Repositories) throws -> Broken {
                try .init(json: JSON.parse(try scene.text("measured/rule-codes/\(name).json")))
            }

            static func keep(_ scene: Fleet.Application.Sweep.Checks.Repositories) async throws {
                _ = try await Fleet.Application.Sweep.Lint.run([
                    "sh", "-c", "mkdir -p \"$1/kept\" && cp -R \"$1/measured/.\" \"$1/kept/\" && rm -rf \"$1/measured\" \"$1\"/break-*.jsonl", "sh", scene.work,
                ])
            }

            @Test(.hang)
            func `a package is owed until it is measured, is measured once, and is owed again when its own code changes`() async throws {
                try await Self.scene { scene, breaks in
                    try await breaks.plan(now: 100)
                    #expect(Swift.Set(try Self.shards(scene).joined()) == ["app", "core", "leaf"])
                    #expect(try Self.shards(scene).count == 3)
                    try scene.write(#"{"shards": [["core"]]}"#, at: "break.json")
                    _ = try await Self.measure(scene, breaks, answering: [(0, Self.place + "\n" + #"{"breaks":4,"places":1}"#, "", false)])
                    let line = try JSON.parse(try scene.text("break-1.jsonl"))
                    #expect(Swift.String(line["state"]) == "red")
                    #expect(Swift.String(line["detail"]) == "1 of 4 changes noticed by no test: Sources/Kit.swift:3")
                    let kept = try Self.kept("core", in: scene)
                    #expect(Swift.String(line["measurement"]["key"]) == Breaks.measurement(of: try Breaks.nodes(in: scene.work)["core"])?.key)
                    #expect(kept.lines.count == 2)
                    try await Self.keep(scene)
                    try await breaks.plan()
                    #expect(Swift.Set(try Self.shards(scene).joined()) == ["app", "leaf"])
                    #expect(!scene.holds("break-0.jsonl"))
                    let held = try Broken(json: JSON.parse(try scene.text("kept/rule-codes/core.json")))
                    let other = Broken(code: "other", judge: held.judge, at: held.at, check: held.check, lines: held.lines)
                    try scene.write(try other.json.serialize(), at: "kept/rule-codes/core.json")
                    try await breaks.plan()
                    #expect(Swift.Set(try Self.shards(scene).joined()) == ["app", "core", "leaf"])
                }
            }

            @Test(.hang)
            func `a package whose code stands at another head keeps its result there, without a run`() async throws {
                try await Self.scene { scene, breaks in
                    let sha = try #require(scene.heads["core"]).sha
                    let code = try await Fleet.Application.Sweep.code(of: "core", in: "\(scene.work)/userfleet/core")
                    let earlier = try #require(Git.Object.ID(rawValue: Swift.String(repeating: "a", count: 40)))
                    try Fleet.Application.Compose.make("\(scene.work)/kept/rule-codes")
                    let check = Sweep.Check(name: "core", owner: "rule-codes", sha: earlier, state: .red, detail: "said")
                    try scene.write(try Broken(code: code, judge: Breaks.judge, at: 1, check: check, lines: [try JSON.parse(Self.place)]).json.serialize(), at: "kept/rule-codes/core.json")
                    try await breaks.plan()
                    #expect(!(try Self.shards(scene).joined().contains("core")))
                    let line = try JSON.parse(try scene.text("break-0.jsonl"))
                    #expect(Swift.String(line["sha"]) == sha)
                    #expect(Swift.String(line["detail"]) == "said")
                    #expect(try Self.kept("core", in: scene).lines.count == 1)
                }
            }

            @Test(.hang)
            func `a package with many changes is judged some at a time, and one the time cuts goes on from there`() async throws {
                try await Self.scene { scene, breaks in
                    try scene.write(#"{"shards": [["core"]]}"#, at: "break.json")
                    let waiting = (0, #"{"breaks":900,"not judged yet":700,"places":0}"#, "", false)
                    let asked = try await Self.measure(scene, breaks, answering: [waiting, (124, "", "", true)])
                    #expect(asked.count == 2)
                    #expect(asked.first.map { Swift.Array($0.prefix(4)) } == ["rule", "codes", "break", "--json"])
                    #expect(asked.first?.suffix(4) == ["--most", "200", "--repository", "rule-codes/core"])
                    #expect(!scene.holds("break-1.jsonl"))
                    let half = try Self.kept("core", in: scene)
                    #expect(half.check == nil)
                    #expect(half.verdicts.count == 2)
                    try await Self.keep(scene)
                    try await breaks.plan()
                    #expect(try Self.shards(scene).joined().contains("core"))
                    try await scene.prepare("break")
                    try scene.write(#"{"shards": [["core"]]}"#, at: "break.json")
                    _ = try await Self.measure(scene, breaks, answering: [(0, #"{"breaks":900,"places":0}"#, "", false)])
                    #expect(try Self.kept("core", in: scene).check?.state == .green)
                    #expect(try scene.text("checklogs/core.verdicts.jsonl").split(separator: "\n").count == 3)
                }
            }

            @Test(.hang)
            func `a package that cannot be measured is notrun with the reason`() async throws {
                try await Self.scene { scene, breaks in
                    try scene.write(#"{"shards": [["core"]]}"#, at: "break.json")
                    _ = try await Self.measure(scene, breaks, answering: [(2, #"{"state":"unmeasured","reason":"the tests gave no coverage record"}"#, "", false)])
                    let line = try JSON.parse(try scene.text("break-1.jsonl"))
                    #expect(Swift.String(line["state"]) == "notrun")
                    #expect(Swift.String(line["detail"]) == "the tests gave no coverage record")
                    #expect(try Self.kept("core", in: scene).lines.isEmpty)
                }
            }

            @Test(.hang)
            func `a package no change of which is judged in a whole shard's time is notrun, and a later one stays owed`() async throws {
                try await Self.scene { scene, breaks in
                    try scene.write(#"{"shards": [["core", "leaf"]]}"#, at: "break.json")
                    var breaks = breaks
                    breaks.shard = 1
                    try await breaks.measure { _, _, _ async throws(Fleet.Error) in (124, "", "", true) }
                    let line = try JSON.parse(try scene.text("break-1.jsonl"))
                    #expect(Swift.String(line["name"]) == "core")
                    #expect(Swift.String(line["detail"]) == "none of its changes was judged within 5 hours")
                    #expect(!scene.holds("measured/rule-codes/leaf.json"))
                }
            }

            @Test(.hang)
            func `the command plans the repositories it names without a shard, and measures with one`() async throws {
                try await Self.scene { scene, breaks in
                    var breaks = breaks
                    breaks.only = ["core leaf"]
                    try await breaks.run()
                    #expect(Swift.Set(try Self.shards(scene).joined()) == ["core", "leaf"])
                    try scene.write(#"{"shards": [[]]}"#, at: "break.json")
                    breaks.shard = 1
                    try await breaks.run()
                    #expect(!scene.holds("measured/rule-codes/core.json"))
                }
            }

            @Test(.hang)
            func `a package of another organization is not broken, and its check is empty`() async throws {
                try await Self.scene { scene, breaks in
                    let sha = try #require(scene.heads["core"]).sha
                    try scene.write(#"[{"name": "core", "owner": "rule-forks", "sha": "\#(sha)"}]"#, at: "heads.json")
                    try await breaks.plan(now: 100)
                    #expect(try Self.shards(scene).isEmpty)
                    let line = try JSON.parse(try scene.text("break-0.jsonl"))
                    #expect(Swift.String(line["state"]) == "empty")
                    #expect(Swift.String(line["detail"]) == Breaks.elsewhere)
                }
            }

            @Test
            func `the command reads its shard and its work directory from its options`() throws {
                let command = try Command.parse(Breaks.self, from: ["--shard", "2", "--work", "w", "--only", "a"], initial: .init())
                #expect(command.shard == 2)
                #expect(command.work == "w")
                #expect(command.only == ["a"])
            }
        }
    }
#endif
