#if Command
    import Fleet_Command_Test_Support
    import File_System
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Fleet_Policy
    import Sweep
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Lint {
        @Suite(.tested) struct Test {
            @Test(.tested)
            func `the lines the source check says for the job's log are those of rule codes lint`() {
                let text = "target import edge: x\nrule codes lint: cannot read y\nrule codes ci source: clean (exit 0)\n"

                #expect(Fleet.Application.Sweep.Lint.said(text) == ["rule codes lint: cannot read y"])
            }

            @Test(.tested, arguments: [("unimported product", true), ("target import edge", false)])
            func `a finding the dependency's sources can answer asks for the dependencies`(rule: Swift.String, asks: Swift.Bool) {
                let report =
                    #"{"measurements": [{"engine": "swift-linter", "verdict": {"state": "failed", "findings": [{"identifier": ""#
                    + rule + #""}]}}]}"#

                #expect(Fleet.Application.Sweep.Lint.reading(report, root: "/work/lintfleet/a").needsDependencies == asks)
            }

            @Test(.tested)
            func `a fork whose inventory row states no upstream says why no upstream traits are known`() throws {
                let inventory = try Fleet::Fleet.Inventory(
                    Swift.Array(#"{"placement": [{"repository": "rule-forks/a-b", "class": "fork"}]}"#.utf8)
                )
                let row = inventory["rule-forks/a-b"]

                let read = Fleet.Application.Fork.standing(Fleet::Fleet.Repository.Standing(row, in: inventory), of: row, at: ".")

                #expect(read.standing.defaults == nil)
                #expect(read.line?.hasSuffix("for rule-forks/a-b") == true)
            }

            @Test(.tested, .hang)
            func `a repository reached after the deadline has no line, as one the shard does not hold`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-lint-tests", key: "", suffix: "")
                let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-lint-"))"
                defer { Fleet.Application.Sweep.remove(work) }
                try Fleet.Application.Compose.make(work)
                try Fleet.Application.Compose.write(#"{"shards": [["a", "b"]]}"#, at: "\(work)/lint.json")
                try Fleet.Application.Compose.write(#"[{"name": "a", "sha": "aeddc88"}, {"name": "b", "sha": "3c905cd"}]"#, at: "\(work)/heads.json")
                try Fleet.Application.Compose.write(#"{"placement": []}"#, at: "\(work)/placement.json")
                try Fleet.Application.Compose.write(#"{"roles": []}"#, at: "\(work)/census-roles.json")

                try await Fleet.Application.Sweep.Lint(
                    shard: 1,
                    work: work,
                    inventory: "\(work)/placement.json",
                    roles: "\(work)/census-roles.json",
                    deadline: 0
                ).lint()

                #expect(try Fleet::Fleet.Composition.text(at: File.Path("\(work)/lint-1.jsonl")).isEmpty)
                #expect(!File.System.Stat.exists(at: File.Path("\(work)/lintfleet/a")))
            }

            #if !os(Windows)
                static let sha = Swift.String(repeating: "1", count: 40)

                static let clean = #"{"measurements": [{"engine": "swift-linter", "verdict": {"state": "passed", "findings": []}}]}"#

                static let lacking =
                    #"{"measurements": [{"engine": "swift-linter", "verdict": {"state": "failed", "findings": [{"identifier": "unimported product"}]}}]}"#

                static let rule = """
                    for each; do [ "$before" = --root ] && [ -e "$each/.swiftpm/configuration/mirrors.json" ] && echo pinned >> ../answers/pinned; before=$each; done
                    case "$*" in
                      *"package validate"*) cat ../answers/package; exit "$(cat ../answers/package-code)";;
                      *" source "*)
                        if [ -e ../answers/resolved ]; then cat ../answers/again; else cat ../answers/source; fi
                        echo 'rule codes lint: one line for the log' >&2
                        exit "$(cat ../answers/source-code)";;
                    esac
                    """

                private static func stage(source: Swift.String = clean, row: Swift.String = #"{"repository": "rule-codes/json", "class": "atom"}"#) throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("rule", Self.rule)
                    try stage.tool(
                        "swift",
                        "case \"$*\" in --version) echo 'swift version 6.4.4';; *) ls .swiftpm/configuration 2> /dev/null > '\(stage.root)/answers/listed'; touch '\(stage.root)/answers/resolved'; echo resolving; exit \"$(cat '\(stage.root)/answers/swift-code')\";; esac"
                    )
                    for (name, text) in [("source", source), ("again", Self.clean), ("source-code", "0"), ("package", "valid\n"), ("package-code", "0"), ("swift-code", "0")] {
                        try stage.write(text, to: "answers/\(name)")
                    }
                    try stage.write(#"{"shards": [["json"]]}"#, to: "here/work/lint.json")
                    try stage.write(#"[{"name": "json", "sha": "\#(Self.sha)"}]"#, to: "here/work/heads.json")
                    try stage.write(#"{"placement": [\#(row)]}"#, to: "here/placement.json")
                    try stage.write(#"{"roles": []}"#, to: "here/roles.json")
                    try stage.write("ref: refs/heads/main\n", to: "here/work/lintfleet/json/.git/HEAD")
                    return stage
                }

                private static func run(
                    _ stage: Fleet.Application.Stage,
                    deadline: Swift.Int = 300,
                    exit code: Swift.Int32 = 0
                ) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(
                        "sweep",
                        "lint",
                        "1",
                        "--rule",
                        "rule",
                        "--inventory",
                        "placement.json",
                        "--roles",
                        "roles.json",
                        "--deadline",
                        "\(deadline)",
                        exit: code,
                        in: "here"
                    )
                }

                @Test(.tested, .hang)
                func `a repository gets one line with both checks, and its checkout goes`() async throws {
                    let stage = try Self.stage()
                    let ended = try await Self.run(stage)
                    #expect(ended.out.contains("json: rule codes lint: one line for the log\n"))
                    #expect(ended.out.contains(#"json: source 0, package 0, {"swift-linter":0}, unmeasured 0, "#))
                    #expect(ended.out.contains("shard 1: 1 of 1 repositories in "))
                    let lines = try Fleet.Application.Sweep.lines("\(stage.root)/here/work/lint-1.jsonl")
                    #expect(lines.map { Swift.String($0["name"]) } == ["json"])
                    #expect(lines.map { Swift.String($0["sha"]) } == [Self.sha])
                    #expect(lines.map { Swift.Bool($0["measured"]) } == [true])
                    #expect(try stage.text("here/work/lintlogs/json.source.json") == Self.clean)
                    #expect(try stage.text("here/work/lintlogs/json.source.txt") == "rule codes lint: one line for the log\n")
                    #expect(try stage.text("here/work/lintlogs/json.package.txt") == "valid\n")
                    #expect(try stage.text("here/work/inventory.json") == stage.text("here/placement.json"))
                    #expect(try stage.text("here/work/roles.json") == stage.text("here/roles.json"))
                    #expect(try !stage.exists("here/work/lintfleet/json"))
                    #expect(try !stage.calls.contains { $0.hasPrefix("swift ") })
                }

                @Test(.tested, .hang)
                func `a repository that the time does not reach is named, in the work directory the option gives`() async throws {
                    let stage = try Self.stage()
                    try stage.write(#"{"shards": [["text"]]}"#, to: "here/other/lint.json")
                    try stage.write(#"[{"name": "text", "sha": "\#(Self.sha)"}]"#, to: "here/other/heads.json")
                    let ended = try await stage.run(
                        "sweep",
                        "lint",
                        "1",
                        "--work",
                        "other",
                        "--rule",
                        "rule",
                        "--inventory",
                        "placement.json",
                        "--roles",
                        "roles.json",
                        "--deadline",
                        "0",
                        in: "here"
                    )
                    #expect(ended.out.hasPrefix("text: the shard's time ran out before this repository; it has no line\nshard 1: 0 of 1 repositories in "))
                }

                @Test(.tested, .hang)
                func `an unimported product is judged again with the dependencies, and stands when they do not resolve`() async throws {
                    let stage = try Self.stage(source: Self.lacking)
                    let ended = try await Self.run(stage)
                    #expect(ended.out.contains(#"json: source 0, package 0, {"swift-linter":0}, "#))
                    #expect(try stage.calls.contains("swift package resolve --enable-all-traits"))
                    #expect(try stage.text("here/work/lintlogs/json.resolve.txt") == "resolving\n")
                    let failing = try Self.stage(source: Self.lacking)
                    try failing.write("1", to: "answers/swift-code")
                    let stands = try await Self.run(failing)
                    #expect(stands.out.contains("json: swift package resolve ended with 1; the lint stands without the dependencies\n"))
                    #expect(stands.out.contains(#"json: source 0, package 0, {"swift-linter":1}, "#))
                }

                @Test(.tested, .hang)
                func `a repository of reproducers gets the repository rules only`() async throws {
                    let stage = try Self.stage(row: #"{"repository": "rule-codes/json", "class": "atom", "ci": "per-issue"}"#)
                    try stage.write("\n  \nREADME-family-unset\n", to: "answers/package")
                    try stage.write("1", to: "answers/package-code")
                    let ended = try await Self.run(stage)
                    #expect(ended.out.contains("json: excepted: its inventory row states ci: per-issue, "))
                    #expect(ended.out.contains("; package 1\n"))
                    let line = try #require(try Fleet.Application.Sweep.lines("\(stage.root)/here/work/lint-1.jsonl").first)
                    #expect(Swift.String(line["package_first"]) == "README-family-unset")
                    #expect(try stage.text("here/work/lintlogs/json.package.txt") == "\n  \nREADME-family-unset\n")
                    #expect(try !stage.calls.contains { $0.contains(" source ") })
                    #expect(try !stage.exists("here/work/lintfleet/json"))
                }

                @Test(.tested, .hang, arguments: ["", #", "ci": "per-issue""#])
                func `a repository that is being linted when the time ends has no line`(ci: Swift.String) async throws {
                    let stage = try Self.stage(row: #"{"repository": "rule-codes/json", "class": "atom"\#(ci)}"#)
                    try stage.tool("rule", Self.rule.replacing("cat ../answers/package;", with: "sleep 3600;"))
                    let ended = try await Self.run(stage, deadline: 60)
                    #expect(ended.out.contains("json: the shard's time ran out while this repository was linted; it has no line\n"))
                    #expect(ended.out.contains("shard 1: 0 of 1 repositories in "))
                    #expect(try stage.text("here/work/lint-1.jsonl").isEmpty)
                    #expect(try !stage.exists("here/work/lintfleet/json"))
                }

                @Test(.tested, .hang)
                func `on a list, a lint of the same sources and rules is reused`() async throws {
                    let stage = try Self.stage(source: Self.lacking)
                    let list = try Sweep::Sweep.List(parsing: #"[{"name": "rule-codes/json", "sha": "\#(Self.sha)", "role": "row"}]"#)
                    try stage.write(list.text, to: "here/work/list.json")
                    try stage.write(#"[{"name": "json", "sha": "\#(Self.sha)"}]"#, to: "here/work/graph.json")
                    try stage.write("ref: refs/heads/main\n", to: "here/work/lintpinned/json/.git/HEAD")
                    let first = try await Self.run(stage)
                    #expect(first.out.contains("json: source 0, "))
                    #expect(try stage.text("answers/listed").contains("mirrors.json"))
                    #expect(try !stage.exists("answers/pinned"))
                    #expect(try stage.exists("here/work/keyed-lint--lint-1.jsonl"))
                    let listing = Fleet.Application.Sweep.Listing(list: list, work: "\(stage.root)/here/work")
                    try listing.remember(in: "\(stage.root)/sweeps", run: "runs/7", started: "then")
                    try stage.write(try stage.text("sweeps/listed/lint.jsonl"), to: "here/work/listed-lint.jsonl")
                    let calls = try stage.calls.count { $0.hasPrefix("rule ") }

                    let second = try await Self.run(stage)
                    #expect(second.out.contains("json: reused from runs/7\n"))
                    #expect(try stage.calls.count { $0.hasPrefix("rule ") } == calls)
                    #expect(try Fleet.Application.Sweep.lines("\(stage.root)/here/work/lint-1.jsonl").count == 1)
                }

                @Test(.tested, .hang)
                func `on a list, a reused lint keeps its counts and rules and leaves out its sites, also from a line kept with them`() async throws {
                    let finding = #"{"identifier": "rule", "severity": "warning", "fileID": "Sources/A.swift", "line": "3", "column": "1", "message": "m"}"#
                    let stage = try Self.stage(source: #"{"measurements": [{"engine": "swiftlint", "verdict": {"state": "failed", "findings": [\#(finding)]}}]}"#)
                    let list = try Sweep::Sweep.List(parsing: #"[{"name": "rule-codes/json", "sha": "\#(Self.sha)", "role": "row"}]"#)
                    try stage.write(list.text, to: "here/work/list.json")
                    try stage.write(#"[{"name": "json", "sha": "\#(Self.sha)"}]"#, to: "here/work/graph.json")
                    _ = try await Self.run(stage)
                    let measured = try #require(try Fleet.Application.Sweep.lines("\(stage.root)/here/work/lint-1.jsonl").first)
                    #expect(measured["sites"].array?.count == 1)
                    let members = (measured.object ?? []).filter { $0.key != "sites" }.map { ($0.key, $0.value) }

                    let listing = Fleet.Application.Sweep.Listing(list: list, work: "\(stage.root)/here/work")
                    try listing.remember(in: "\(stage.root)/sweeps", run: "runs/7", started: "then")
                    let small = try stage.text("sweeps/listed/lint.jsonl")
                    #expect(!small.contains(#""sites""#))
                    let kept = try JSON.parse(small)
                    let large = JSON.object((kept.object ?? []).map { ($0.key, $0.key == "line" ? measured : $0.value) }).serialize() + "\n"
                    #expect(large.contains(#""sites""#))

                    for text in [large, small] {
                        try stage.write(text, to: "here/work/listed-lint.jsonl")
                        try stage.write(text, to: "sweeps/listed/lint.jsonl")
                        let again = try await Self.run(stage)
                        #expect(again.out.contains("json: reused from runs/7\n"))
                        let reused = try #require(try Fleet.Application.Sweep.lines("\(stage.root)/here/work/lint-1.jsonl").first)
                        #expect(reused == .object(members))
                        try listing.remember(in: "\(stage.root)/sweeps", run: "runs/8", started: "later")
                        #expect(try stage.text("sweeps/listed/lint.jsonl") == small)
                    }
                }

                @Test(.tested, .hang)
                func `a repository that cannot be fetched has a line that says so`() async throws {
                    let stage = try Self.stage()
                    Fleet.Application.Sweep.remove("\(stage.root)/here/work/lintfleet/json")
                    let work = "\(stage.root)/here/work"
                    try await Fleet.Application.Sweep.Lint(
                        work: work,
                        rule: "rule",
                        inventory: "\(stage.root)/here/placement.json",
                        roles: "\(stage.root)/here/roles.json"
                    ).lint(site: "\(stage.root)/nowhere", clock: Fleet.Application.Stage.Still())
                    let line = try #require(try Fleet.Application.Sweep.lines("\(work)/lint-1.jsonl").first)
                    #expect(Swift.String(line["detail"]) == "not fetched")
                    #expect(try stage.text("here/work/lintlogs/json.fetch.txt").contains("cannot fetch rule-codes/json at \(Self.sha): git "))
                }

                @Test(.tested, .hang, arguments: [0, 2])
                func `a shard that lint.json lacks is refused`(shard: Swift.Int) async throws {
                    let stage = try Self.stage()
                    let ended = try await stage.run("sweep", "lint", "\(shard)", exit: 2, in: "here")
                    #expect(ended.err.contains("rule codes sweep lint: "))
                    #expect(ended.err.contains("lint.json has no shard \(shard)"))
                    try stage.write("{}", to: "here/work/lint.json")
                    let empty = try await stage.run("sweep", "lint", "1", exit: 2, in: "here")
                    #expect(empty.err.contains("lint.json has no shard 1"))
                }

                @Test(.tested, .hang)
                func `a repository that the heads do not name is refused`() async throws {
                    let stage = try Self.stage()
                    try stage.write("[]", to: "here/work/heads.json")
                    let ended = try await Self.run(stage, exit: 2)
                    #expect(ended.err.contains("heads.json gives no commit of json"))
                }

                @Test(.tested, .hang) func `arguments that no program can take are an error that names the program`() async {
                    let error = await #expect(throws: Fleet::Fleet.Error.self) { try await Fleet.Application.Sweep.Lint.ended(["git", "a\0b"]) }
                    #expect(error.map { "\($0)".contains("cannot run git a") } == true)
                }

                @Test(.tested, .hang)
                func `a program's code is its exit status, or 128 and the signal that ended it`() async throws {
                    let exited = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "echo out; echo err >&2; exit 3"])
                    #expect(exited.code == 3 && exited.out == "out\n" && exited.err == "err\n" && exited.signal == nil)
                    let killed = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "kill -9 $$"])
                    #expect(killed.code == 137 && killed.signal == 9)
                }
            #endif

            @Test(.tested)
            func `the first line that says something is the first that is not blank`() {
                #expect(Fleet.Application.Sweep.Lint.first("\n \t\nerror: a\nerror: b\n") == "error: a")
                #expect(Fleet.Application.Sweep.Lint.first(" \n").isEmpty)
            }

            @Test(.tested)
            func `the lint is named by its rules, and by the commit where they are not known`() {
                #expect(Fleet.Application.Sweep.Lint.rules(listing: "", built: "abc", revisions: [:]) == "lint:commit abc")
                #expect(
                    Fleet.Application.Sweep.Lint.rules(listing: "a b", built: "abc", revisions: [:])
                        == Fleet::Fleet.Sweep.Lint.Identity.id(listing: "a b", revisions: [:], rules: Fleet::Fleet.Policy.current.rules)
                )
            }

            @Test(.tested)
            func `without a stated program the lint runs as this one`() throws {
                #expect(try Fleet.Application.Sweep.Lint.program("other") == "other")
                #expect(try Fleet.Application.Sweep.Lint.program("") == "\(Fleet::Fleet.Source.Application.Executable.path())")
            }

            @Test(.tested)
            func `a report that is not JSON measures nothing`() {
                #expect(!Fleet.Application.Sweep.Lint.reading("Killed\n", root: "/a").complete)
            }
        }
    }
#endif
