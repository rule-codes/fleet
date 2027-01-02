#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import Git_Client
    import JSON
    import Process
    import Fleet
    import Fleet_Sweep
    import Environment
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Push {
        @Suite(.instance) struct Test {
            @Test
            func `each organization's token is read from its own variable`() {
                #expect(Fleet.Application.Sweep.Push.variable("rule-codes") == "PUSH_TOKEN_RULE_CODES")
                #expect(Fleet.Application.Sweep.Push.variable("rule-interfaces") == "PUSH_TOKEN_RULE_INTERFACES")
            }

            static func git(_ arguments: [Swift.String], at directory: Swift.String) async throws -> Swift.String {
                let run = try await Fleet.Application.Sweep.Lint.run(["git", "-C", directory] + arguments)
                #expect(run.code == 0, "git \(arguments.joined(separator: " ")): \(run.err)")
                return run.out.split(separator: "\n").first.map(Swift.String.init) ?? ""
            }

            static func remote(_ name: Swift.String, site: Swift.String, scratch: Swift.String) async throws -> Swift.String {
                let source = "\(scratch)/\(name)"
                try Fleet.Application.Compose.make(source)
                _ = try await git(["init", "-q", "-b", "main"], at: source)
                try Fleet.Application.Compose.write("first\n", at: "\(source)/Fixture.txt")
                _ = try await git(["add", "-A"], at: source)
                _ = try await git(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "first"], at: source)
                let bare = "\(site)/rule-codes/\(name)"
                try Fleet.Application.Compose.make(bare)
                _ = try await git(["init", "-q", "--bare", "-b", "main"], at: bare)
                _ = try await git(["push", "-q", bare, "main"], at: source)
                return try await git(["rev-parse", "HEAD"], at: source)
            }

            @Test(.hang)
            func `a kept change is pushed where main stands at its head, and left where main moved`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-push-tests", key: "", suffix: "")
                let root = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-push-"))"
                defer { Fleet.Application.Sweep.remove(root) }
                let site = "\(root)/site"
                let work = "\(root)/work"
                try Fleet.Application.Compose.make("\(work)/patches")
                let a = try await Self.remote("a", site: site, scratch: "\(root)/scratch")
                let b = try await Self.remote("b", site: site, scratch: "\(root)/scratch")
                let patch = """
                    diff --git a/Fixture.txt b/Fixture.txt
                    --- a/Fixture.txt
                    +++ b/Fixture.txt
                    @@ -1 +1 @@
                    -first
                    +fixed

                    """
                try Fleet.Application.Compose.write(patch, at: "\(work)/patches/a.patch")
                try Fleet.Application.Compose.write(patch, at: "\(work)/patches/b.patch")
                try Fleet.Application.Compose.write("moved\n", at: "\(root)/scratch/b/Fixture.txt")
                _ = try await Self.git(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qam", "moved"], at: "\(root)/scratch/b")
                _ = try await Self.git(["push", "-q", "\(site)/rule-codes/b", "main"], at: "\(root)/scratch/b")
                try Fleet.Application.Compose.write(
                    """
                    {"name":"a","sha":"\(a)","tool":"fix","verdict":"kept"}
                    {"name":"b","sha":"\(b)","tool":"fix","verdict":"kept"}
                    {"name":"c","sha":"\(b)","tool":"fix","verdict":"discarded"}

                    """,
                    at: "\(work)/harness-p.jsonl"
                )

                var command = Fleet.Application.Sweep.Push(work: work, site: "file://\(site)")
                try await command.run()

                let lines = try Fleet.Application.Sweep.lines("\(work)/pushed.jsonl")
                #expect(lines.map { Swift.String($0["name"]) } == ["a", "b"])
                #expect(Swift.String(lines[0]["outcome"]) == "pushed")
                let main = try await Self.git(["rev-parse", "main"], at: "\(site)/rule-codes/a")
                #expect(Swift.String(lines[0]["commit"]) == main)
                #expect(try await Self.git(["show", "main:Fixture.txt"], at: "\(site)/rule-codes/a") == "fixed")
                #expect(try await Self.git(["rev-parse", "main^"], at: "\(site)/rule-codes/a") == a)
                #expect(Swift.String(lines[1]["outcome"]) == "left")
                #expect(Swift.String(lines[1]["reason"]).hasPrefix("main moved from \(b.prefix(7)) to "))
                #expect(try await Self.git(["show", "main:Fixture.txt"], at: "\(site)/rule-codes/b") == "moved")
            }

            @Test
            func `the first line of an error that git heads as one is told, and else the whole error`() {
                func error(_ text: Swift.String) -> Git.Client.Error { .command(arguments: ["push"], termination: .exited(code: 1), stdout: [], stderr: Swift.Array(text.utf8)) }
                #expect(Fleet.Application.Sweep.Push.first(error("hint: a\nerror: b\nfatal: c\n")) == "error: b")
                #expect(Fleet.Application.Sweep.Push.first(error("To x\nfatal: c\n")) == "fatal: c")
                #expect(Fleet.Application.Sweep.Push.first(error("To x\n ! [remote rejected] main\n")) == " ! [remote rejected] main")
                #expect(Fleet.Application.Sweep.Push.first(error("hint: a\n")) == "\(error("hint: a\n"))")
                #expect(Fleet.Application.Sweep.Push.first(.object("x")) == "\(Git.Client.Error.object("x"))")
            }

            #if !os(Windows)
                static let patch = "diff --git a/Fixture.txt b/Fixture.txt\n--- a/Fixture.txt\n+++ b/Fixture.txt\n@@ -1 +1 @@\n-first\n+fixed\n"

                @Test(.hang)
                func `a change that has no patch, does not apply, cannot be read or is refused is left with its reason`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let site = "\(stage.root)/site"
                    let proven = try await Self.remote("a", site: site, scratch: "\(stage.root)/scratch")
                    try stage.write(Self.patch, to: "good.patch")
                    try stage.write(Self.patch.replacing("-first", with: "-other"), to: "bad.patch")
                    let command = Fleet.Application.Sweep.Push(site: "file://\(site)")
                    func reason(_ change: Fleet.Application.Sweep.Push.Change, of name: Swift.String = "a") async throws -> Swift.String {
                        let into = "\(stage.root)/into"
                        Fleet.Application.Sweep.remove(into)
                        let outcome = await command.push(name, owner: "rule-codes", proven: proven, change: change, message: "m", into: into)
                        guard case .refused(let reason) = outcome else { throw Fleet.Error.process("\(outcome)") }
                        return reason
                    }
                    #expect(try await reason(.patch("\(stage.root)/none.patch")) == "its patch is missing")
                    #expect(try await reason(.patch("a\0b")) == "its patch is missing")
                    #expect(try await reason(.patch("\(stage.root)/good.patch"), of: "gone").hasPrefix("main could not be read: "))
                    #expect(try await reason(.patch("\(stage.root)/bad.patch")).hasPrefix("the patch did not apply: error: "))
                    #expect(try await reason(.readme(site)).contains(site))
                    _ = try await Self.git(["config", "receive.hideRefs", "refs/heads/main"], at: "\(site)/rule-codes/a")
                    #expect(try await reason(.patch("\(stage.root)/good.patch")).hasPrefix("the push was refused:  ! [remote rejected]"))
                    #expect(try await Self.git(["rev-parse", "main"], at: "\(site)/rule-codes/a") == proven)
                }

                @Test(.hang)
                func `a README that git does not take is left with git's reason`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let root = stage.root
                    let proven = try await Self.remote("a", site: "\(root)/site", scratch: "\(root)/scratch")
                    try stage.tool("git", "case \" $* \" in *' remote '*) ;; *' add '*) echo 'fatal: no room' >&2; exit 1;; esac; PATH=${PATH#*:} exec git \"$@\"")
                    try stage.write("text\n", to: "a.md")
                    await #expect(processExitsWith: .success) { [root = root as Swift.String, proven = proven as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root)
                            let outcome = await Fleet.Application.Sweep.Push(site: "file://\(root)/site")
                                .push("a", owner: "rule-codes", proven: proven, change: .readme("\(root)/a.md"), message: "m", into: "\(root)/into")
                            #expect(outcome == .refused("git could not take the README: fatal: no room"))
                        }
                    }
                }

                @Test(.hang)
                func `git gets the token of each organization that has one, and the others are named`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("[]", to: "work/heads.json")
                    let tokens = ["HOME": stage.root, "PUSH_TOKEN_RULE_CODES": "secret", "PUSH_TOKEN_RULE_FORKS": "third", "PUSH_TOKEN_RULE_INTERFACES": "", "PUSH_TOKEN_RULE_WORKS": "other"]
                    let ended = try await stage.run("sweep", "push", environment: tokens)
                    #expect(
                        ended.out == "::warning::PUSH_TOKEN_RULE_INTERFACES is not set: no kept change in rule-interfaces can be pushed\nkept changes: 0; pushed: 0\n"
                    )
                    let configuration = try stage.text(".gitconfig")
                    #expect(configuration.contains("[url \"https://x-access-token:secret@github.com/rule-codes/\"]\n\tinsteadOf = https://github.com/rule-codes/\n"))
                    #expect(configuration.contains("[url \"https://x-access-token:other@github.com/rule-works/\"]"))
                    #expect(!configuration.contains("rule-interfaces"))
                    #expect(try stage.text("work/pushed.jsonl").isEmpty)
                    #expect(try !stage.exists("work/pushed"))
                    for body in ["exit 1", "kill -9 $$"] {
                        try stage.tool("git", body)
                        #expect(try await stage.run("sweep", "push", environment: tokens).out.contains("::warning::git could not take the token of rule-works\n"))
                    }
                    try stage.tool("git", "")
                    let root = stage.root
                    let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = root as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, ["PUSH_TOKEN_RULE_WORKS": Swift.String(repeating: "x", count: 4_000_000)])
                            await Fleet.Application.Sweep.Push().authorize()
                        }
                    }
                    let said = Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self)
                    #expect(said.contains("::warning::git could not take the token of rule-works\n"))
                }

                @Test(.hang)
                func `the table names each change with its owner, and the message and author asked for are used`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let site = "\(stage.root)/site"
                    let proven = try await Self.remote("a", site: site, scratch: "\(stage.root)/scratch")
                    try stage.write(#"[{"name": "a", "sha": "1", "owner": "rule-codes"}, {"name": "b", "sha": "1", "owner": "rule-works"}]"#, to: "heads.json")
                    try stage.write(Self.patch, to: "work/patches/a.patch")
                    try stage.write(#"{"name": "b", "sha": "2", "tool": "fix", "verdict": "kept"}"# + "\n", to: "work/harness-1.jsonl")
                    try stage.write(#"{"name": "a", "sha": "\#(proven)", "tool": "fix", "verdict": "kept"}"# + "\n", to: "work/harness-2.jsonl")
                    try stage.write("not read", to: "work/harness-3.txt")
                    try stage.write("not read", to: "work/other.jsonl")
                    try stage.write("stale", to: "work/pushed/a/.git/HEAD")
                    let ended = try await stage.run(
                        "sweep",
                        "push",
                        "--site",
                        "file://\(site)",
                        "--heads",
                        "heads.json",
                        "--message",
                        "M",
                        "--name",
                        "N",
                        "--email",
                        "e@example.invalid"
                    )
                    #expect(ended.out == "kept changes: 2; pushed: 1\npushed\trule-codes/a\tpushed to main\nleft\trule-works/b\tits patch is missing\n")
                    #expect(try !stage.exists("work/pushed"))
                    #expect(try await Self.git(["log", "-1", "--format=%s %an %ae", "main"], at: "\(site)/rule-codes/a") == "M N e@example.invalid")
                    let again = try await stage.run("sweep", "push", "--site", "file://\(site)", "--work", "../work", in: "elsewhere")
                    #expect(again.out.contains("left\trule-codes/a\tmain moved from "))
                    #expect(again.out.contains("left\trule-codes/b\t"))
                }

                @Test(.hang)
                func `a line of results that cannot be read ends with the status 2`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("no json\n", to: "work/harness-1.jsonl")
                    #expect(try await stage.run("sweep", "push", "--site", "file:///none", exit: 2).err.hasPrefix("rule codes sweep push: "))
                }
            #endif
        }
    }
#endif

#if Command && !os(Windows)
    extension Fleet.Application.Sweep.Push.Test {
        @Test(.hang) func `on GitHub an organization whose token is not set is not authorized`() async {
            await #expect(processExitsWith: .success) {
                try Fleet.Instance.$current.withValue(.tested) {
                    try Environment.write.unset(Fleet.Application.Sweep.Push.variable("rule-codes"))
                    #expect(!Fleet.Application.Sweep.Push(site: "https://github.com").isAuthorized(for: "rule-codes"))
                }
            }
        }
    }
#endif
