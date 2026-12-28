#if Command
    import Command
    import File_System
    import Git
    import Git_Client
    import JSON
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Rule
    import Rule_Composition
    import Rule_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Synchronization
    import Testing

    @testable import Rule_Command

    extension Rule.Application.Sweep {
        @Suite struct Test {
            @Test
            func `the conformances check has what the shard has left, from thirty minutes to two hours`() {
                #expect(Rule.Application.Sweep.Reports.conforming(left: .seconds(16200)) == .seconds(7200))
                #expect(Rule.Application.Sweep.Reports.conforming(left: .seconds(4000)) == .seconds(4000))
                #expect(Rule.Application.Sweep.Reports.conforming(left: .seconds(10)) == .seconds(1800))
            }

            @Test func `the help lists each step once, by the name the step gives itself`() {
                var help = ""
                Command.Help<Rule.Application.Sweep>().serialize(Rule.Application.Sweep.schema, into: &help)
                let steps = Rule.Application.Sweep.configuration.abstract
                    .drop { $0 != ":" }.split { ": ,.".contains($0) }.map(Swift.String.init).filter { $0 != "and" }
                #expect(steps.count == 46)
                for step in steps { #expect(help.split(separator: "\n").count { $0.hasPrefix("  \(step) ") || $0 == "  \(step)" } == 1, "\(step)") }
            }

            #if !os(Windows)
                @Test(.hang)
                func `a step that is named runs, and ends the process as the step says`() async throws {
                    let stage = try Rule.Application.Stage()
                    let ended = try await stage.run("sweep", "compare", "a", "b", exit: 2)
                    #expect(ended.err.contains("rule codes sweep compare: "))
                    #expect(ended.err.contains("--platform names no platform"))
                }

                @Test(.hang)
                func `a run that writes no output is stopped with its children, and one that writes runs to its end`() async throws {
                    let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-silence-tests", key: "", suffix: "")
                    let directory = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-silence-"))"
                    try Rule.Application.Compose.make(directory)
                    defer { Rule.Application.Sweep.remove(directory) }
                    let tool = Rule.Application.Compose(platform: "linux", configuration: "debug")
                    let folder = File.Directory(try Rule.Application.Compose.path(directory))
                    let silent = try await tool.run(
                        ["/bin/sh", "-c", "echo started; sleep 120 & sleep 120"],
                        shown: "a silent run",
                        in: folder,
                        log: "\(directory)/silent.log",
                        timeout: .seconds(100),
                        silence: .seconds(4)
                    )
                    #expect(silent.status == .signaled(signal: 9))
                    #expect(Rule.Application.Sweep.Part.Run.silent(silent.text))
                    #expect(silent.text.hasPrefix("started"))
                    let writing = try await tool.run(
                        ["/bin/sh", "-c", "for i in 1 2 3 4; do echo $i; sleep 2; done; exit 3"],
                        shown: "a run that writes",
                        in: folder,
                        log: "\(directory)/writing.log",
                        timeout: .seconds(100),
                        silence: .seconds(4)
                    )
                    #expect(writing.status == .exited(code: 3))
                    #expect(!Rule.Application.Sweep.Part.Run.silent(writing.text))
                }

                @Test
                func `a command gets the same environment at every depth of nested runs`() async throws {
                    let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-environment-tests", key: "", suffix: "")
                    let directory = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-environment-"))"
                    try Rule.Application.Compose.make(directory)
                    defer { Rule.Application.Sweep.remove(directory) }
                    let tool = Rule.Application.Compose(platform: "linux", configuration: "debug")
                    let folder = File.Directory(try Rule.Application.Compose.path(directory))
                    for silence in [Duration.seconds(30), nil] {
                        let run = try await tool.run(
                            ["/usr/bin/env"],
                            shown: "env",
                            in: folder,
                            log: "\(directory)/env.log",
                            timeout: .seconds(30),
                            silence: silence
                        )
                        let names = run.text.split(separator: "\n").map { $0.prefix { $0 != "=" } }
                        #expect(run.status == .exited(code: 0))
                        #expect(!names.contains("_"))
                        #expect(!names.contains("SHLVL"))
                    }
                }
            #endif

            @Test
            func `a hung run names the last test that started, and the repository whose tests list it`() {
                let xctest = """
                    Test Case 'Parser.testFirst' started at 2026-12-16 11:00:00.000
                    Test Case 'Parser.testFirst' passed (0.001 seconds)
                    Test Case 'Parser.testHangs' started at 2026-12-16 11:00:00.002
                    """
                #expect(Rule.Application.Sweep.Part.Run.started(in: xctest) == "Parser.testHangs")
                let testing = """
                    ◇ Suite Reader started.
                    ◇ Test reads() started.
                    ✔ Test reads() passed after 0.001 seconds.
                    ◇ Test waits() started.
                    """
                #expect(Rule.Application.Sweep.Part.Run.started(in: testing) == "waits()")
                #expect(Rule.Application.Sweep.Part.Run.started(in: "Building for debugging...") == nil)
                let chunk: [(name: Swift.String, modules: [Swift.String])] = [("json", ["JSON_Tests"]), ("yaml", ["YAML_Tests"])]
                let listed = ["JSON_Tests.Parser/testFirst", "JSON_Tests.Parser/testHangs", "YAML_Tests.Reader/waits()", "JSON_Tests.Writer/writes()"]
                #expect(Rule.Application.Sweep.Part.Run.place(of: "Parser.testHangs", among: chunk, listed: listed)?.name == "json")
                #expect(Rule.Application.Sweep.Part.Run.place(of: "waits()", among: chunk, listed: listed)?.name == "yaml")
                #expect(Rule.Application.Sweep.Part.Run.place(of: "unknown()", among: chunk, listed: listed) == nil)
            }

            @Test
            func `a head is read with the organization that holds it, and one that names none is of rule-codes`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-heads-tests", key: "", suffix: "")
                let file = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-heads-")).json"
                try Rule.Application.Compose.write(
                    """
                    [{"name": "cloudflare", "owner": "rule-interfaces", "sha": "aeddc88"}, {"name": "json", "sha": "3c905cd"}]
                    """,
                    at: file
                )
                defer { Rule.Application.Sweep.remove(file) }
                let heads = try Rule.Application.Sweep.heads(file)
                #expect(heads["cloudflare"] == .init(sha: "aeddc88", owner: "rule-interfaces"))
                #expect(heads["json"] == .init(sha: "3c905cd", owner: "rule-codes"))
            }

            @Test(.hang)
            func `a part holds the closure across organizations, and compose does not refuse it`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-graph-tests", key: "", suffix: "")
                let fleet = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-graph-"))"
                defer { Rule.Application.Sweep.remove(fleet) }
                let manifests = [
                    "census": #".package(url: "https://github.com/rule-interfaces/github.git", branch: "main"),"#,
                    "github": #".package(url: "https://github.com/rule-codes/email", branch: "main"),"#,
                    "email": #".package(url: "https://github.com/apple/swift-nio.git", from: "2.0.0"),"#,
                ]
                for (name, line) in manifests {
                    try Rule.Application.Compose.make("\(fleet)/\(name)")
                    try Rule.Application.Compose.write("// swift-tools-version: 6.4\n\(line)\n", at: "\(fleet)/\(name)/Package.swift")
                }
                let nodes = try await Rule.Application.Sweep.Graph.nodes(
                    fleet: fleet,
                    heads: [
                        "census": .init(sha: "a09faa3", owner: "rule-works"),
                        "github": .init(sha: "1", owner: "rule-interfaces"),
                        "email": .init(sha: "2"),
                    ],
                    inventory: .init(rows: [])
                )
                let plan = Rule.Composition.Plan(nodes: nodes, budget: 1, tested: ["census"], prefix: "linux")
                #expect(plan.parts.map { $0.members } == [["census", "email", "github"]])

                var members: [Rule.Composition.Member] = []
                for name in plan.parts[0].members {
                    members.append(
                        .init(
                            name: .init(_unchecked: name),
                            checkout: File.Directory(File.Path("\(fleet)/\(name)")),
                            entries: ["Package.swift"],
                            manifest: .init(name: .init(_unchecked: name), toolsVersion: .init(major: 6, minor: 4, patch: 0), dependencies: [], targets: [])
                        )
                    )
                }
                let part = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-part-"))"
                defer { Rule.Application.Sweep.remove(part) }
                try Rule.Application.Compose.make("\(part)/.build/checkouts/swift-nio")
                try Rule.Application.Compose.write(
                    #".package(url: "https://github.com/apple/swift-system", from: "1.0.0"),"#,
                    at: "\(part)/.build/checkouts/swift-nio/Package.swift"
                )
                let directory = File.Directory(try File.Path(part))
                #expect(throws: Never.self) { try Rule.Application.Compose.refuse(fetched: directory, naming: members) }

                try Rule.Application.Compose.make("\(part)/.build/checkouts/keychain")
                try Rule.Application.Compose.write(
                    manifests["github"] ?? "",
                    at: "\(part)/.build/checkouts/keychain/Package.swift"
                )
                #expect(throws: Rule.Error.self) { try Rule.Application.Compose.refuse(fetched: directory, naming: members) }
            }

            @Test
            func `a fetch the server refused without a sign-in is no failure of the machine or the network`() {
                for message in [
                    "fatal: could not read Username for 'https://github.com': No such device or address",
                    "fatal: Cannot prompt because user interactivity has been disabled.",
                ] {
                    let error = Rule.Application.Sweep.text(
                        .command(arguments: ["fetch"], termination: .exited(code: 128), stdout: [], stderr: Swift.Array(message.utf8))
                    )
                    #expect(error == "git fetch: \(message)")
                    #expect(Rule.Application.Sweep.unfetched(error).map(\.kind) == [.failed])
                }
                let lost = Rule.Application.Sweep.unfetched("fatal: unable to access 'https://github.com/a/b/': Could not resolve host: github.com")
                #expect(lost.map(\.kind) == [.network, .network, .network, .network])
            }

            @Test
            func `an error of git names the command and what git said, and any other error itself`() {
                #expect(Rule.Application.Sweep.text(.object("a b")) == "\(Git.Client.Error.object("a b"))")
                #expect(throws: Git.Client.Error.self) { try Rule.Application.Sweep.reference("a b") }
            }

            @Test
            func `a former name of a repository leads to the one that has it now`() {
                let renames = Rule.Application.Sweep.renames(in: ["json": .init(sha: "1", owner: "rule-works", former: ["rfc-json"]), "text": .init(sha: "2")])
                #expect(renames == .init(["rfc-json": .init(owner: "rule-works", name: "json")]))
            }

            #if !os(Windows)
                @Test
                func `a work file that is not JSON is named, and lines that are not there are none`() throws {
                    let stage = try Rule.Application.Stage()
                    try stage.write("{", to: "torn.json")
                    try stage.write("{\"a\": 1}\n\n{\n", to: "torn.jsonl")
                    let file = #expect(throws: Rule.Error.self) { try Rule.Application.Sweep.read("\(stage.root)/torn.json") }
                    #expect(file.map { "\($0)".contains("\(stage.root)/torn.json is not JSON: ") } == true)
                    let line = #expect(throws: Rule.Error.self) { try Rule.Application.Sweep.lines("\(stage.root)/torn.jsonl") }
                    #expect(line.map { "\($0)".contains("a line of \(stage.root)/torn.jsonl is not JSON: ") } == true)
                    #expect(try Rule.Application.Sweep.lines("\(stage.root)/none.jsonl").isEmpty)
                    try stage.write("{\"a\": 1}\n\n{\"a\": 2}\n", to: "whole.jsonl")
                    #expect(try Rule.Application.Sweep.lines("\(stage.root)/whole.jsonl").map { Swift.Int($0["a"]) } == [1, 2])
                }

                @Test
                func `a head states its former names and whether it can be read, and a graph its nodes`() throws {
                    let stage = try Rule.Application.Stage()
                    try stage.write(#"[{"name": "json", "sha": "1", "former": ["rfc-json"], "unreadable": true}]"#, to: "heads.json")
                    #expect(try Rule.Application.Sweep.heads("\(stage.root)/heads.json") == ["json": .init(sha: "1", former: ["rfc-json"], isUnreadable: true)])
                    try stage.write("{}", to: "none.json")
                    #expect(try Rule.Application.Sweep.heads("\(stage.root)/none.json").isEmpty)
                    #expect(try Rule.Application.Sweep.graph("\(stage.root)/none.json").isEmpty)
                    try stage.write(#"[{"name": "json", "deps": ["text"]}]"#, to: "graph.json")
                    #expect(try Rule.Application.Sweep.graph("\(stage.root)/graph.json").map(\.dependencies) == [["text"]])
                }

                @Test(.hang)
                func `a repository is fetched at its head once, and one that cannot be is tried four times and leaves nothing`() async throws {
                    let stage = try Rule.Application.Stage()
                    let script = """
                        export GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@example.com GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@example.com
                        set -e; mkdir -p "$1"; cd "$1"; git init -q -b main .; echo a > a.txt; git add .; git commit -q -m 1; git rev-parse HEAD
                        """
                    let made = try await Rule.Application.Sweep.Lint.run(["sh", "-c", script, "sh", "\(stage.root)/site/rule-codes/json"])
                    let head = Rule.Application.Sweep.Head(sha: made.out.filter { !$0.isWhitespace })
                    let site = "file://\(stage.root)/site"
                    try stage.write("stale\n", to: "fleet/json/stale.txt")
                    let failed = await Rule.Application.Sweep.fetch(["json", "text"], heads: ["json": head], into: "\(stage.root)/fleet", site: site)
                    #expect(failed.map(\.name) == ["text"])
                    #expect(failed.map(\.error) == ["the heads do not name it"])
                    let nameless = await Rule.Application.Sweep.fetch(["json"], heads: ["json": .init(sha: "main")], into: "\(stage.root)/other", site: site)
                    #expect(nameless.map(\.error.description).first?.contains("main is not the commit of json") == true)
                    #expect(try stage.text("fleet/json/a.txt") == "a\n")
                    #expect(try !stage.exists("fleet/json/stale.txt"))
                    let json = "\(stage.root)/fleet/json"
                    #expect(try await Rule.Application.Sweep.Lint.run(["git", "-C", json, "rev-parse", "main"]).out == head.sha + "\n")
                    #expect(try await Rule.Application.Sweep.Lint.run(["git", "-C", json, "remote", "get-url", "origin"]).out == "\(site)/rule-codes/json\n")
                    try stage.write("kept\n", to: "fleet/json/a.txt")
                    try await Rule.Application.Sweep.fetch("json", at: head, into: "\(stage.root)/fleet", site: site)
                    #expect(try stage.text("fleet/json/a.txt") == "kept\n")

                    let clock = Rule.Application.Stage.Still()
                    let lost = await #expect(throws: Rule.Error.self) {
                        try await Rule.Application.Sweep.fetch("gone", at: head, into: "\(stage.root)/fleet", site: site, clock: clock)
                    }
                    #expect(lost.map { "\($0)".contains("cannot fetch rule-codes/gone at \(head.sha): git ") } == true)
                    #expect(clock.slept.withLock { $0 } == [.seconds(5), .seconds(10), .seconds(15)])
                    #expect(try !stage.exists("fleet/gone"))
                    for (name, sha) in [("json", "main"), ("a\0b", head.sha)] {
                        await #expect(throws: Rule.Error.self) {
                            try await Rule.Application.Sweep.fetch(name, at: .init(sha: sha), into: "\(stage.root)/other", site: site, clock: clock)
                        }
                    }
                    #expect(clock.slept.withLock(\.count) == 3)
                    let ended = Rule.Application.Stage.Still(isCancelled: true)
                    await #expect(throws: Rule.Error.self) {
                        try await Rule.Application.Sweep.fetch("gone", at: head, into: "\(stage.root)/fleet", site: site, clock: ended)
                    }
                }

                @Test(.hang)
                func `what is removed is gone with all it holds, and what is not there is no fault`() throws {
                    let stage = try Rule.Application.Stage()
                    try stage.write("a", to: "folder/inner/a.txt")
                    Rule.Application.Sweep.remove("\(stage.root)/folder")
                    #expect(try !stage.exists("folder"))
                    Rule.Application.Sweep.remove("\(stage.root)/folder")
                    Rule.Application.Sweep.remove("a\0b")
                    #if os(Linux)
                        Rule.Application.Sweep.remove("/proc/version")
                        #expect(File.System.Stat.exists(at: "/proc/version"))
                    #endif
                }
            #endif
        }
    }
#endif
