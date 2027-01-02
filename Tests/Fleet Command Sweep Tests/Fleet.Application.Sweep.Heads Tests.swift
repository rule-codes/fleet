#if Command
    import Fleet_Command_Test_Support
    import Environment
    import JSON
    import NIST_FIPS_180
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Heads {
        @Suite(.instance) struct Test {
            typealias Heads = Fleet.Application.Sweep.Heads

            static let shas = ["a", "b", "c", "d"].map { Swift.String(repeating: $0, count: 40) }

            @Test
            func `a file of heads is sorted by name and owner, and holds only text that JSON reads back`() throws {
                let odd = "a \"quote\", a \\ and\n\r\t\u{1}\u{1F}\u{20}\u{E9}"
                let text = Heads.text([
                    .init(name: "text", owner: "rule-codes", sha: "3"), .init(name: "json", owner: "rule-works", sha: "2"),
                    .init(name: "json", owner: "rule-codes", sha: "1", description: odd),
                ])
                #expect(text.hasSuffix("},{\"name\":\"json\",\"owner\":\"rule-works\",\"sha\":\"2\"},{\"name\":\"text\",\"owner\":\"rule-codes\",\"sha\":\"3\"}]\n"))
                #expect(text.contains("\\u0001\\u001f \u{E9}\""))
                #expect(Swift.String(try JSON.parse(text)[0]["description"]) == odd)
            }

            @Test
            func `an answer gives a head for each repository with a name and a commit, and no other organization's profile`() throws {
                let lines = try Heads.parse(
                    """
                    {"name": "json", "sha": "1", "description": "reads"}

                    {"name": "", "sha": "2"}
                    {"name": "empty", "sha": ""}
                    {"name": ".github", "sha": "3"}
                    """
                )
                let own = Heads.entries(lines: lines, organization: "rule-codes")
                #expect(own.map(\.name) == ["json", ".github"])
                #expect(own.first == .init(name: "json", owner: "rule-codes", sha: "1", description: "reads"))
                #expect(Heads.entries(lines: lines, organization: "rule-works").map(\.name) == ["json"])
                #expect(throws: Fleet.Error.self) { try Heads.parse("{") }
            }

            @Test
            func `a head asked for takes the place of the pushed one, whatever the capitals`() {
                let entries: [Heads.Entry] = [.init(name: "Issues", owner: "rule-codes", sha: "1", description: "d"), .init(name: "json", owner: "rule-codes", sha: "2")]
                #expect(
                    Heads.entries(entries, at: "issues@9 json other@3")
                        == [.init(name: "Issues", owner: "rule-codes", sha: "9", description: "d"), .init(name: "json", owner: "rule-codes", sha: "2")]
                )
                let fork = Heads.entries([.init(name: "a", owner: "rule-forks", sha: "1")], at: "a@9")
                #expect(Heads.text(fork) == #"[{"name":"a","owner":"rule-forks","sha":"9","main":"1"}]"# + "\n")
            }

            @Test
            func `a repository asked for in other capitals is spelled out, one of several that is not there is said, and none at all is refused`() throws {
                try Heads.check([], among: ["json"])
                try Heads.check(["json", "text"], among: ["json"])
                func refusal(_ only: Swift.String...) -> Swift.String {
                    do throws(Fleet.Error) {
                        try Heads.check(only, among: ["json", "Issues", "ISSUES"])
                        return ""
                    } catch {
                        return "\(error)"
                    }
                }
                #expect(refusal("json").isEmpty)
                #expect(refusal("json", "issues").contains("--only spells a repository otherwise: issues (it is Issues)"))
                #expect(refusal("a", "b").contains("--only names no public repository: a, b"))
            }

            @Test
            func `an answer is whole when at most five repositories fewer were read, for any count`() {
                #expect(Heads.complete(read: 5, total: 10))
                #expect(!Heads.complete(read: 4, total: 10))
                #expect(Heads.complete(read: 0, total: .min))
                #expect(!Heads.complete(read: 0, total: .max))
                #expect(Heads.complete(read: .max, total: .max))
            }

            @Test
            func `a pinned repository takes the commit given, or its pushed head`() throws {
                let entries: [Heads.Entry] = [.init(name: "json", owner: "rule-codes", sha: "1"), .init(name: "json", owner: "rule-works", sha: "9")]
                let pinned = try Heads.pinned(["json", "json=", "json=2", "rule=a=b"], entries: entries)
                #expect(pinned.map(\.name) == ["json", "json", "json", "rule"])
                #expect(pinned.map(\.sha) == ["1", "1", "2", "a=b"])
                #expect(throws: Fleet.Error.self) { try Heads.pinned(["rule"], entries: entries) }
                #expect(throws: Fleet.Error.self) { try Heads.pinned([""], entries: entries) }
            }

            @Test
            func `the organizations read are the census's own, else the three, and the forks where they are asked for`() throws {
                #expect(Heads.organizations(held: try JSON.parse(#"{"owners": ["a", "", "b"]}"#)) == ["a", "b"])
                #expect(Heads.organizations(held: try JSON.parse("{}")) == ["rule-codes", "rule-interfaces", "rule-works"])
                #expect(Heads.organizations(["a"], forks: true) == ["a", "rule-forks"])
                #expect(Heads.organizations(["rule-forks"], forks: true) == ["rule-forks"])
                #expect(Heads.organizations(["a"], forks: false) == ["a"])
            }

            @Test
            func `the folder of a file is what stands before its last slash`() {
                #expect(Heads.directory(of: "a/b/heads.json") == "a/b")
                #expect(Heads.directory(of: "heads.json") == ".")
            }

            #if !os(Windows)
                static let github = """
                    case "$*" in
                      *repos/*/compare/*) cat "$ANSWERS/dates-$(echo "$2" | cut -d/ -f3)";;
                      *org=rule-codes*until=*) cat "$ANSWERS/then";;
                      *until=*) ;;
                      *totalCount*) cat "$ANSWERS/total";;
                      *org=rule-codes*) cat "$ANSWERS/codes";;
                      *org=rule-forks*) cat "$ANSWERS/forks";;
                      *org=*) ;;
                      *lists/*) cat "$ANSWERS/list";;
                      *contents/listed?ref*) [ -e "$ANSWERS/listed" ] || { echo 'no folder' >&2; exit 1; }; cat "$ANSWERS/listed";;
                      *contents/listed/*) echo "kept";;
                      *commits/main*) echo "dddddddddddddddddddddddddddddddddddddddd";;
                    esac
                    """

                private static func stage() throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("gh", github)
                    try stage.write("2\n", to: "answers/total")
                    try stage.write("{\"name\": \"json\", \"sha\": \"\(shas[0])\", \"description\": \"d\"}\n{\"name\": \"text\", \"sha\": \"\(shas[1])\"}\n", to: "answers/codes")
                    try stage.write("{\"name\": \"a-b\", \"sha\": \"\(shas[2])\"}\n", to: "answers/forks")
                    return stage
                }

                private static func run(
                    _ stage: Fleet.Application.Stage,
                    _ options: Swift.String...,
                    exit code: Swift.Int32 = 0,
                    environment: [Swift.String: Swift.String] = [:]
                ) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(
                        ["sweep", "heads"] + options,
                        exit: code,
                        environment: environment.merging(["ANSWERS": "\(stage.root)/answers"]) { first, _ in first }
                    )
                }

                @Test(.hang)
                func `the heads of three organizations are written, with those asked for in their place`() async throws {
                    let stage = try Self.stage()
                    let ended = try await Self.run(stage, "--only", "text", "--at", "text@\(Self.shas[3])")
                    #expect(ended.out == "2 public repositories\ntext at \(Self.shas[3])\n")
                    #expect(try await Self.run(stage, "--only", "json gone").out == "--only also names gone, which is no public repository\n2 public repositories\n")
                    _ = try await Self.run(stage, "--only", "text", "--at", "text@\(Self.shas[3])")
                    #expect(
                        try stage.text("work/heads.json")
                            == "[{\"name\":\"json\",\"owner\":\"rule-codes\",\"sha\":\"\(Self.shas[0])\",\"description\":\"d\"},"
                            + "{\"name\":\"text\",\"owner\":\"rule-codes\",\"sha\":\"\(Self.shas[3])\"}]\n"
                    )
                    let asked = try stage.calls.filter { $0.contains("--paginate") }.prefix(3)
                    #expect(asked.count == 3)
                    for (call, organization) in zip(asked, Fleet.Application.Sweep.Heads.organizations) { #expect(call.contains("org=\(organization) ")) }
                }

                @Test(.hang)
                func `an old commit gives the heads of the last moment it was one, and a commit that still is one the pushed heads`() async throws {
                    let stage = try Self.stage()
                    let pushed = "2 public repositories\n"
                    try stage.write("2026-12-26T18:46:03Z\n", to: "answers/dates-json")
                    #expect(try await Self.run(stage, "--while", "rule-codes/json \(Self.shas[0])").out == pushed)
                    #expect(try !stage.calls.contains { $0.contains("until=") })

                    try stage.write("2026-12-26T18:46:03Z\n2026-12-26T18:46:03Z\n2026-12-27T02:56:11Z\n2026-12-26T23:24:44Z\n", to: "answers/dates-json")
                    try stage.write("{\"name\": \"json\", \"sha\": \"\(Self.shas[2])\"}\n{\"name\": \"text\", \"sha\": \"\"}\n", to: "answers/then")
                    let ended = try await Self.run(stage, "--while", "rule-codes/json \(Self.shas[2])")
                    #expect(ended.out == "the heads as they stood at 2026-12-26T23:24:43Z\n1 public repositories\n")
                    #expect(try stage.text("work/heads.json") == "[{\"name\":\"json\",\"owner\":\"rule-codes\",\"sha\":\"\(Self.shas[2])\"}]\n")
                    #expect(try stage.calls.contains { $0.contains("repos/rule-codes/json/compare/\(Self.shas[2])...\(Self.shas[0])?") })
                    #expect(try stage.calls.count { $0.contains("until=2026-12-26T23:24:43Z") } == 3)

                    try stage.write("2026-12-26T20:00:00Z\n2026-12-26T21:00:00Z\n", to: "answers/dates-text")
                    let both = ["--while", "json \(Self.shas[2])", "--while", "text \(Self.shas[3])"]
                    #expect(try await stage.run(["sweep", "heads"] + both, environment: ["ANSWERS": "\(stage.root)/answers"]).out.hasPrefix("the heads as they stood at 2026-12-26T20:59:59Z\n"))
                    try stage.write("2026-12-27T00:00:00Z\n", to: "answers/dates-text")
                    #expect(try await stage.run(["sweep", "heads"] + both, environment: ["ANSWERS": "\(stage.root)/answers"]).out.hasPrefix("the heads as they stood at 2026-12-27T00:00:00Z\n"))
                }

                @Test(.hang)
                func `a commit that names no repository, or that GitHub gives no time of, is refused`() async throws {
                    let stage = try Self.stage()
                    #expect(try await Self.run(stage, "--while", "json", exit: 2).err.contains("--while \"json\" is not \"<repository> <commit>\""))
                    #expect(try await Self.run(stage, "--while", "gone 1", exit: 2).err.contains("--while names no public repository: gone"))
                    try stage.write("", to: "answers/dates-json")
                    #expect(try await Self.run(stage, "--while", "json 1", exit: 2).err.contains("GitHub gives no time of 1 of json"))
                    try stage.write("then\n", to: "answers/dates-json")
                    #expect(try await Self.run(stage, "--while", "json 1", exit: 2).err.contains("\"then\" is no time of a commit of json"))
                    #expect(try await Self.run(stage, "--while", "json 1", "--list", "1", exit: 2).err.contains("--list and --while do not go together"))
                }

                @Test(.hang)
                func `the organizations are what a census holds, and a lost page gives the status 1`() async throws {
                    let stage = try Self.stage()
                    try stage.write(#"{"owners": ["rule-codes"]}"#, to: "held.json")
                    try stage.write("4\n", to: "answers/total")
                    let forked = try await Self.run(stage, "--held", "held.json", "--forks", "--into", "heads.json")
                    #expect(forked.out == "3 public repositories\n")
                    #expect(try stage.text("heads.json").contains("{\"name\":\"a-b\",\"owner\":\"rule-forks\""))
                    #expect(try stage.calls.count { $0.contains("--paginate") } == 2)
                    try stage.write("8\n", to: "answers/total")
                    let lost = try await Self.run(stage, "--held", "held.json", exit: 1)
                    #expect(lost.err == "read 2 of 8 repositories\n")
                    try stage.write("", to: "answers/total")
                    #expect(try await Self.run(stage).err.isEmpty)
                    try stage.write("\(Swift.Int.max)\n", to: "answers/total")
                    #expect(try await Self.run(stage, exit: 1).err == "read 2 of \(Swift.Int.max) repositories\n")
                }

                @Test(.hang)
                func `the output holds the start and each pinned head`() async throws {
                    let stage = try Self.stage()
                    let ended = try await Self.run(stage, "--output", "--pin", "json", "--pin", "rule=\(Self.shas[2])", environment: ["GITHUB_OUTPUT": "\(stage.root)/output"])
                    #expect(ended.out.contains("\njson at \(Self.shas[0])\nrule at \(Self.shas[2])\n"))
                    let output = try stage.text("output").split(separator: "\n").map(Swift.String.init)
                    #expect(output.dropFirst() == ["json=\(Self.shas[0])", "rule=\(Self.shas[2])"])
                    let started = try #require(output.first.flatMap { $0.split(separator: "=").last }.map(Swift.String.init))
                    #expect(try #require(Fleet.Application.Sweep.Claim.seconds(started)) > 1_797_755_640)
                    try stage.write("", to: "output")
                    _ = try await Self.run(stage, environment: ["GITHUB_OUTPUT": "\(stage.root)/output"])
                    #expect(try stage.text("output").isEmpty)
                }

                @Test(.hang)
                func `what cannot be asked or read is named, with the status 2`() async throws {
                    let stage = try Self.stage()
                    let unnamed = try await Self.run(stage, "--at", "json@1", "--only", "", exit: 2)
                    #expect(unnamed.err.contains("rule codes sweep heads: "))
                    #expect(unnamed.err.contains("--at needs --only: name the same repositories there"))
                    #expect(try stage.calls.isEmpty)
                    let unknown = try await Self.run(stage, "--only", "gone", exit: 2)
                    #expect(unknown.err.contains("--only names no public repository: gone"))
                    try stage.tool("gh", "echo 'no token' >&2; exit 4")
                    let refused = try await Self.run(stage, exit: 2)
                    #expect(refused.err.contains("gh failed: no token"))
                }

                @Test(.hang)
                func `gh that cannot be started is named`() async throws {
                    await #expect(processExitsWith: .success) {
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Environment.write("PATH", to: "/none")
                            await #expect(throws: Fleet.Error.self) { try await Fleet.Application.Sweep.Heads.gh(["api"]) }
                        }
                    }
                }

                static func list() throws -> Sweep::Sweep.List {
                    try .init(
                        parsing: """
                            [{"name": "json", "sha": "\(shas[0])", "role": "row"},
                             {"name": "rule-works/shop", "sha": "\(shas[1])", "role": "released"},
                             {"name": "apple/swift-log", "sha": "\(shas[2])", "role": "package", "version": "1.2.3"}]
                            """
                    )
                }

                @Test(.hang)
                func `a list gives its own commits, is kept beside the file with its earlier results, and pins tools at their pushed heads`() async throws {
                    let stage = try Self.stage()
                    let list = try Self.list()
                    try stage.write(list.text, to: "answers/list")
                    try stage.write("linux.jsonl\nnotes.md\n", to: "answers/listed")
                    let ended = try await Self.run(stage, "--list", list.digest.hex, "--only", "json", "--output", "--pin", "rule", "--pin", "json=\(Self.shas[1])", "--pin", "lint=")
                    #expect(ended.out.hasPrefix("the list \(list.digest.hex): 2 repositories, 1 of them rows, 1 packages from outside\n2 public repositories\n"))
                    #expect(ended.out.contains("rule at \(Self.shas[3])\njson at \(Self.shas[1])\nlint at \(Self.shas[3])\n"))
                    #expect(
                        try stage.text("work/heads.json")
                            == "[{\"name\":\"json\",\"owner\":\"rule-codes\",\"sha\":\"\(Self.shas[0])\"},{\"name\":\"shop\",\"owner\":\"rule-works\",\"sha\":\"\(Self.shas[1])\"}]\n"
                    )
                    #expect(try stage.text("work/list.json") == list.text)
                    #expect(try stage.text("work/listed-linux.jsonl") == "kept\n")
                    #expect(try !stage.exists("work/listed-notes.md"))
                    #expect(try stage.calls.first?.contains("repos/rule-codes/.github/contents/lists/\(list.digest.hex).json?ref=sweeps") == true)
                    #expect(try stage.calls.count { $0.contains("commits/main") } == 2)
                }

                @Test(.hang)
                func `a list is read from the repository of the run, and no earlier result is no fault`() async throws {
                    let stage = try Self.stage()
                    let list = try Self.list()
                    try stage.write(list.text, to: "answers/list")
                    let ended = try await Self.run(stage, "--list", list.digest.hex, environment: ["GITHUB_REPOSITORY": "a/b"])
                    #expect(ended.err.contains("no result is kept for lists: "))
                    #expect(try stage.calls.first?.contains("repos/a/b/contents/lists/") == true)
                }

                @Test(.hang)
                func `a list with other commits, another digest or without a repository asked for is refused`() async throws {
                    let stage = try Self.stage()
                    let list = try Self.list()
                    try stage.write(list.text, to: "answers/list")
                    let replaced = try await Self.run(stage, "--list", list.digest.hex, "--only", "json", "--at", "json@1", exit: 2)
                    #expect(replaced.err.contains("--list and --at do not go together"))
                    let unknown = try await Self.run(stage, "--list", list.digest.hex, "--only", "json gone lost", exit: 2)
                    #expect(unknown.err.contains("--only names gone, lost, which the list does not hold"))
                    let other = Swift.String(repeating: "0", count: 64)
                    let mistaken = try await Self.run(stage, "--list", other, exit: 2)
                    #expect(mistaken.err.contains("the list kept as \(other) has the digest \(list.digest.hex)"))
                }
            #endif
        }
    }
#endif
