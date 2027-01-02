#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Checks {
        struct Repositories {
            typealias Answer = (code: Swift.Int, out: Swift.String, err: Swift.String, late: Swift.Bool)

            let work: Swift.String
            var heads: [Swift.String: Fleet.Application.Sweep.Head] = [:]
            var answers: [Swift.String: Answer] = [:]
            var effect: (Swift.String) async throws(Fleet.Error) -> Void = { _ in }
            var isFetched = true
            private(set) var asked: [[Swift.String]] = []
        }
    }

    extension Fleet.Application.Sweep.Checks.Repositories {
        static let packages = [("app", "core"), ("core", "leaf"), ("leaf", "")]

        init(with more: [Swift.String] = []) async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-fleet-tests", key: "", suffix: "")
            let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-fleet-"))"
            try Fleet.Application.Compose.make(work)
            self.init(work: try Fleet.Application.Conformances.absolute(work))
            for (name, below) in Self.packages + more.map({ ($0, "") }) {
                let sha = try await Script.package(name, taking: below, in: "\(work)/origin/rule-codes")
                heads[name] = .init(sha: sha)
            }
            answers = [
                "allocations": (0, #"{"package":"core","state":"green","counted":2,"over":0}"#, "a note\n", false),
                "ci": (0, "valid\n", "", false),
                "unused": (0, #"{"package":"core","names":3,"unused names":1,"dependents":["app"]}"#, "", false),
                "hidden": (
                    0,
                    #"{"package":"core","functions":4,"hidden":0,"unknown":1,"clean":3,"task local":0,"global":0,"clock":0,"random":0,"environment":0,"files":0,"network":0,"processes":0}"#,
                    "", false
                ),
                "hops": (0, #"{"package":"core","functions":4,"switches":2,"spawns":0,"unknown":0,"neither":2}"#, "", false),
                "secrets": (0, #"{"package":"core","marked":2,"leaks":0,"unknown":1}"#, "", false),
                "traps": (
                    0,
                    #"{"state":"place","check":"traps","place":"p","digest":"d","list":"finding","file":"Sources/A.swift","line":4,"code":"a!"}"#
                        + "\n" + #"{"places":1,"places per list":{"finding":1},"reasons that count":0}"#,
                    "", false
                ),
                "waivers": (0, #"{"places":0,"places per list":{},"reasons that count":0}"#, "", false),
            ]
        }

        func remove() { Fleet.Application.Sweep.remove(work) }

        func write(_ text: Swift.String, at file: Swift.String) throws { try Fleet.Application.Compose.write(text, at: "\(work)/\(file)") }

        func text(_ file: Swift.String) throws -> Swift.String { try Fleet::Fleet.Composition.text(at: File.Path("\(work)/\(file)")) }

        func holds(_ file: Swift.String) -> Swift.Bool { File.System.Stat.exists(at: File.Path("\(work)/\(file)")) }

        func prepare(_ kind: Swift.String, platforms: [Swift.String] = []) async throws {
            let origins = heads.mapValues { Fleet.Application.Sweep.Head(sha: $0.sha) }
            for (name, head) in origins {
                for folder in ["checkfleet", "pinned", "userfleet"] where heads[name]?.owner == head.owner {
                    Fleet.Application.Sweep.remove("\(work)/\(folder)/\(name)")
                    guard isFetched else { continue }
                    try await Fleet.Application.Sweep.fetch(name, at: head, into: "\(work)/\(folder)", site: "\(work)/origin")
                }
            }
            let graph = origins.keys.sorted().map { name in
                Fleet::Fleet.Composition.Plan.Node(
                    name: name,
                    kind: nil,
                    files: 1,
                    dependencies: Self.packages.filter { $0.0 == name && !$0.1.isEmpty }.map(\.1),
                    platforms: name == "core" ? platforms : [],
                    content: origins[name]?.sha ?? ""
                ).json
            }
            try write(JSON.array(graph).serialize(), at: "graph.json")
            let listed = heads.map { name, head in
                JSON.object([
                    ("name", .string(name)), ("owner", .string(head.owner)), ("sha", .string(head.sha)), ("unreadable", .bool(head.isUnreadable)),
                ])
            }
            try write(JSON.array(listed).serialize(), at: "heads.json")
            try write(#"{"shards": [[], ["core"]], "keys": {"core": "one"}}"#, at: "\(kind).json")
        }

        func list(_ names: [Swift.String]) throws {
            let entries = try names.map { name in
                Sweep::Sweep.List.Entry(name: name, commit: try #require(heads[name].flatMap { Git.Object.ID(rawValue: $0.sha) }))
            }
            try write(try Sweep::Sweep.List(entries).text, at: "list.json")
        }

        mutating func check(
            hidden: Swift.Bool = false,
            places: Swift.Bool = false,
            census: Swift.Bool = false,
            platforms: [Swift.String] = [],
            deadline: Swift.Int = 18000
        ) async throws -> [Swift.String: JSON] {
            try await prepare(hidden ? "hidden" : places ? "places" : "checks", platforms: platforms)
            asked = []
            if census { try write("", at: "census") }
            let command = Fleet.Application.Sweep.Checks(
                shard: 2,
                work: work,
                rule: "rule",
                hidden: hidden,
                places: places,
                census: census ? "\(work)/census" : "",
                run: census ? "runs/1" : "",
                deadline: deadline,
                image: "machine"
            )
            try await command.check { program, directory, _ async throws(Fleet.Error) in
                guard program.first != "swift" || program[1] == "build" else { return (0, "Swift version 6.4\n", "", false) }
                asked.append(program.map { $0.replacing(work, with: "WORK") } + [directory?.replacing(work, with: "WORK") ?? "-"])
                let name = program[0] == "rule" ? program[2] : program[1]
                try await effect(name)
                if program.dropLast().last == "--product", let answer = answers["product"] { return answer }
                if name == "build", !holds("hiddenbuild/workspace-state.json"), let answer = answers["clean build"] { return answer }
                return answers[name] ?? (0, "", "", false)
            }
            var lines: [Swift.String: JSON] = [:]
            for kind in hidden ? ["hidden", "hops", "secrets"] : places ? ["traps", "waivers"] : ["allocations", "validate", "unused"] {
                lines[kind] = try JSON.parse(try text("\(kind)-2.jsonl"))
            }
            return lines
        }

        static func said(_ line: JSON?) -> Swift.String { "\(Swift.String(line?["state"] ?? .null)): \(Swift.String(line?["detail"] ?? .null))" }
    }
#endif
