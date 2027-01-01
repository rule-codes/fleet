#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Command
    import Git
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Fleet_Policy
    import Fleet_Policy_Test_Support
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Reuse {
        @Suite(.tested, .hang) struct Test {
            typealias Stage = Fleet.Application.Stage
            typealias Node = Fleet::Fleet.Composition.Plan.Node

            static let sha = Swift.String(repeating: "a", count: 40)

            static let options = ["--platform", "linux", "--compiler", "Swift version 6.4.4\nTarget: x", "--machine", "image"]

            static func node(_ name: Swift.String, platforms: [Swift.String] = [], outside: [Swift.String] = []) -> Node {
                .init(name: name, kind: nil, files: 1, dependencies: [], platforms: platforms, content: name, outside: outside)
            }

            static func stage(_ nodes: [Node], stored: [(name: Swift.String, check: Swift.String)], resolved: [Swift.String: Swift.String] = [:]) throws -> Stage {
                let stage = try Stage()
                let heads = nodes.map { JSON.object([("name", .string($0.name)), ("owner", "rule-codes"), ("sha", .string(sha))]) }
                try stage.write(JSON.array(heads).serialize(), to: "work/heads.json")
                try stage.write(JSON.array(nodes.map(\.json)).serialize(), to: "work/graph.json")
                let graph = Dictionary(nodes.map { ($0.name, $0) }) { first, _ in first }
                let results = stored.map { name, check in
                    var result = Stage.result(.green, of: name)
                    result.measurement = Fleet::Fleet.Sweep.Subject(name, in: graph)?
                        .measurement(resolved: resolved, compiler: "Swift version 6.4.4", machine: "image", check: check)
                    result.origin = .init(run: "runs/1", at: "then")
                    return ("rule-codes/\(name)", [result])
                }
                try stage.write(Fleet::Fleet.Sweep.Stored(Dictionary(results) { first, _ in first }).text, to: "stored.json")
                try stage.tool("gh", "cat '\(stage.root)/stored.json'")
                return stage
            }

            static func check(platform: Swift.String = "linux", package: Swift.Bool = false, flags: [Swift.String] = []) async throws -> Swift.String {
                var reuse = Fleet.Application.Sweep.Reuse()
                reuse.platform = platform
                reuse.package = package
                reuse.flags = flags
                return try await reuse.check()
            }

            static func run(
                _ stage: Stage,
                _ options: Swift.String...,
                exit code: Swift.Int32 = 0,
                environment: [Swift.String: Swift.String] = [:]
            ) async throws -> Stage.Ended {
                try await stage.run(["sweep", "reuse"] + Self.options + options, exit: code, environment: environment)
            }

            @Test
            func `each option is taken under its name`() throws {
                let options = ["--configuration", "release", "--default-traits", "--without-traits", "a", "--without-traits", "b", "--rule-commit", "c"]
                let command = try Command.parse(Fleet.Application.Sweep.Reuse.self, from: options, initial: .init())
                #expect(command.configuration == "release" && command.commit == "c" && command.defaults)
                #expect(command.untraited == ["a", "b"])
            }

            @Test
            func `a stored result with the present key is reused, an earlier run's repository is left to it, and the rest is run`() async throws {
                let check = try await Self.check()
                let nodes = [Self.node("a"), Self.node("apple", platforms: ["apple"]), Self.node("b"), Self.node("going"), Self.node("moved")]
                let stage = try Self.stage(nodes, stored: [("a", check), ("apple", check), ("b", "another check")])
                try stage.write(
                    try stage.text("work/heads.json").replacing(#"{"name":"moved","owner":"rule-codes","sha":"\#(Self.sha)"}"#, with: #"{"name":"moved","sha":"0"}"#),
                    to: "open/7/heads.json"
                )
                try stage.write(
                    #"{"parts":[{"id":"1","members":["going"],"tested":["going","elsewhere"]},{"id":"2","members":["moved","b"],"tested":["moved","b"]},{"id":"3","members":[],"tested":["b"]}]}"#,
                    to: "open/7/plan.json"
                )
                try stage.write("{}", to: "open/8/plan.json")
                let ended = try await Self.run(stage, "--open", "open", environment: ["GITHUB_REPOSITORY": "o/n"])
                #expect(ended.out.hasPrefix("a: its tests ended"))
                #expect(ended.out.hasSuffix("\ngoing: run 7 still measures this commit\n5 repositories: 1 reused, 1 in an earlier run, 3 to run\n"))
                #expect(try stage.text("work/run.txt") == "apple\nb\nmoved\n")
                let reused = try Sweep::Sweep.Result(json: JSON.parse(stage.text("work/results-reused.jsonl")))
                #expect(reused.name == "a")
                #expect(reused.part == "linux-reused")
                #expect(reused.sha?.description == Self.sha)
                #expect(try stage.calls == ["gh api -H Accept: application/vnd.github.raw repos/o/n/contents/results/linux.json?ref=sweeps"])
            }

            @Test
            func `only the repositories asked for are looked at, and with full or no machine every one of them is run`() async throws {
                let check = try await Self.check()
                let stage = try Self.stage([Self.node("a"), Self.node("b")], stored: [("a", check), ("b", check)])
                #expect(try await Self.run(stage, "--only", "b").out.hasSuffix("\n1 repositories: 1 reused, 0 in an earlier run, 0 to run\n"))
                #expect(try stage.calls == ["gh api -H Accept: application/vnd.github.raw repos/rule-codes/.github/contents/results/linux.json?ref=sweeps"])
                #expect(try await Self.run(stage, "--narrow").out == "0 repositories: 0 reused, 0 in an earlier run, 0 to run\n")
                try stage.write("a", to: "work/tested.txt")
                #expect(try await Self.run(stage, "--narrow", "--repository", "o/n").out.hasSuffix("\n1 repositories: 1 reused, 0 in an earlier run, 0 to run\n"))
                #expect(try stage.calls.last?.contains(" repos/o/n/contents/") == true)
                #expect(try await Self.run(stage, "--full").out == "2 repositories: 0 reused, 0 in an earlier run, 2 to run\n")
                #expect(try await stage.run("sweep", "reuse", "--platform", "linux").out == "2 repositories: 0 reused, 0 in an earlier run, 2 to run\n")
                #expect(try stage.text("work/results-reused.jsonl").isEmpty)
            }

            @Test
            func `a name the graph does not hold ends the command and names it`() async throws {
                let check = try await Self.check()
                let stage = try Self.stage([Self.node("a")], stored: [("a", check)])
                let ended = try await Self.run(stage, "--only", "a rule-codes/a", exit: 2)
                #expect(ended.err.contains("--only names no repository of the graph: rule-codes/a; name each without its owner"))
                #expect(try stage.calls.isEmpty)
            }

            @Test
            func `on Apple's platforms a package that runs there is reused, and one without a head or for Linux alone is not`() async throws {
                let check = try await Self.check(platform: "macos")
                let nodes = [Self.node("a", platforms: ["apple"]), Self.node("b", platforms: ["linux"]), Self.node("lost")]
                let stage = try Self.stage(nodes, stored: nodes.map { ($0.name, check) })
                try stage.write(try stage.text("work/heads.json").replacing(#""name":"lost""#, with: #""name":"found""#), to: "work/heads.json")
                let ended = try await stage.run("sweep", "reuse", "--platform", "macos", "--compiler", "Swift version 6.4.4", "--machine", "image")
                #expect(ended.out.hasSuffix("\n3 repositories: 1 reused, 0 in an earlier run, 2 to run\n"))
                #expect(try stage.text("work/run.txt") == "b\nlost\n")
            }

            @Test
            func `a package measured by itself is reused on each platform, under the flags it was measured with`() async throws {
                let check = try await Self.check(package: true, flags: ["--x"])
                let stage = try Self.stage([Self.node("apple", platforms: ["apple"])], stored: [("apple", check)])
                #expect(try await Self.run(stage, "--package", "--flag=--x").out.hasSuffix("1 repositories: 1 reused, 0 in an earlier run, 0 to run\n"))
                #expect(try await Self.run(stage, "--package").out == "1 repositories: 0 reused, 0 in an earlier run, 1 to run\n")
            }

            @Test
            func `a result stands on the newest release of what it takes from outside`() async throws {
                let made = try Stage()
                let old = try await made.repository("origin/apple/log", tags: ["1.0.0"])
                let node = Self.node("a", outside: ["apple/log"])
                let stage = try Self.stage([node], stored: [("a", try await Self.check())], resolved: ["apple/log": old])
                #expect(try await Self.run(stage, environment: made.redirected).out.hasSuffix("1 repositories: 1 reused, 0 in an earlier run, 0 to run\n"))
                try made.write("", to: "origin/apple/log/file")
                _ = try await made.repository("origin/apple/log", tags: ["1.1.0"])
                #expect(try await Self.run(stage, environment: made.redirected).out == "1 repositories: 0 reused, 0 in an earlier run, 1 to run\n")
                Fleet.Application.Sweep.remove("\(made.root)/origin")
                #expect(try await Self.run(stage, environment: made.redirected).out == "1 repositories: 0 reused, 0 in an earlier run, 1 to run\n")
            }

            @Test
            func `a list reuses what is stored on its versions and keeps it for the next list, also when the branch cannot be read`() async throws {
                let stage = try Self.stage([Self.node("a"), Self.node("b")], stored: [("a", try await Self.check())])
                let rows = ["a", "b"].map { #"{"name":"\#($0)","sha":"\#(Self.sha)","role":"row"}"# }
                try stage.write("[\(rows.joined(separator: ","))]", to: "work/list.json")
                #expect(try await Self.run(stage, "--open", "none").out.hasSuffix("\n2 repositories: 1 reused, 0 in an earlier run, 1 to run\n"))
                #expect(try Sweep::Sweep.Result(json: JSON.parse(stage.text("work/results-reused.jsonl"))).part == "linux-reused")
                try stage.write(try stage.text("work/keyed-linux--reused.jsonl"), to: "work/listed-linux.jsonl")
                try stage.tool("gh", "echo 'no branch' >&2; exit 1")
                let ended = try await Self.run(stage)
                #expect(ended.err == "results/linux.json of rule-codes/.github cannot be read; nothing of it is reused: gh failed: no branch\n\n")
                #expect(ended.out.hasSuffix("\n2 repositories: 1 reused, 0 in an earlier run, 1 to run\n"))
            }

            @Test
            func `without the stored results every repository is run, and a platform or a graph that lacks is refused`() async throws {
                let stage = try Self.stage([Self.node("a")], stored: [])
                try stage.tool("gh", "echo '{'")
                let ended = try await Self.run(stage)
                #expect(ended.err.hasPrefix("results/linux.json of rule-codes/.github cannot be read; nothing of it is reused: "))
                #expect(ended.out == "1 repositories: 0 reused, 0 in an earlier run, 1 to run\n")
                #expect(try await stage.run("sweep", "reuse", exit: 2).err == "rule codes sweep reuse: --platform names no platform\n")
                #expect(try await Self.run(stage, "--work", "none", exit: 2).err.hasPrefix("rule codes sweep reuse: "))
            }

            @Test
            func `the check of another commit of rule is read from that commit`() async throws {
                let stage = try Self.stage([Self.node("a")], stored: [])
                try stage.write("", to: "origin/acme/tool/Sources/Fleet/Fleet.swift")
                let commit = try await stage.repository("origin/acme/tool")
                await #expect(processExitsWith: .success) {
                    [root = stage.root as Swift.String, commit = commit as Swift.String, variables = stage.redirected as [Swift.String: Swift.String]] in
                    try await Fleet.Policy.$current.withValue(.tested) {
                        try Stage.enter(root, variables, in: "\(root)")
                        var reuse = Fleet.Application.Sweep.Reuse()
                        reuse.platform = "linux"
                        reuse.commit = commit
                        let check = try await reuse.check()
                        #expect(check.hasPrefix("linux debug tests:"))
                        let listed = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "origin/acme/tool", "ls-tree", "-r", commit])
                        #expect(check == "linux debug \(Fleet::Fleet.Sweep.Method.tests.version(listing: listed.out, revisions: [:]))")
                        reuse.commit = Swift.String(repeating: "0", count: 40)
                        let error = await #expect(throws: Fleet::Fleet.Error.self) { try await reuse.check() }
                        #expect(error.map { "\($0)" }?.hasPrefix("rule at \(reuse.commit) could not be fetched: ") == true)
                    }
                }
                try stage.tool("git", "case \"$*\" in *ls-tree*) echo torn >&2; exit 1;; esac")
                let torn = try await Self.run(stage, "--rule-commit", commit, exit: 2)
                #expect(torn.err == "rule codes sweep reuse: rule's tree could not be read: torn\n\n")
            }
        }
    }
#endif

#if Command && !os(Windows)
    extension Fleet.Application.Sweep.Reuse.Test {
        @Test func `where rule's engine is a package of its own the fetch of another commit takes its blobs`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.tool("git", Fleet.Application.Stage.engine)
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                try await Fleet.Policy.$current.withValue(.acme(identity: .init(engine: "leaf"))) {
                    try Fleet.Application.Stage.enter(root, in: "\(root)")
                    var reuse = Fleet.Application.Sweep.Reuse()
                    reuse.platform = "linux"
                    reuse.commit = Swift.String(repeating: "c", count: 40)
                    _ = try await reuse.check()
                }
            }
            let fetch = "git -C work/measuring.git fetch -q --depth 1 https://github.com/acme/tool \(Swift.String(repeating: "c", count: 40))"
            let calls = try stage.calls
            #expect(calls.contains(fetch), "\(calls)")
        }
    }
#endif
