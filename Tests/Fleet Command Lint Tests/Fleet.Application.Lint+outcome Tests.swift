#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Byte
    import Environment
    import File_System
    import Git
    import Git_Client
    import NIST_FIPS_180
    import Fleet
    import Fleet_Source_Policy
    import Fleet_Source_Profile
    import Lint_Check_Repair
    import Lint_Check_Report
    import Synchronization
    import Fleet_Policy
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command
    @testable import Fleet_Source

    extension Fleet.Application.Lint {
        @Suite(.tested, .hang) struct `Outcome Test` {
            typealias Lint = Fleet.Application.Lint
            typealias Stage = Fleet.Application.Stage

            final class Bench: Sendable {
                let stage: Stage
                let asked = Mutex<[Swift.String]>([])
                let said = Mutex<[Swift.String]>([])
                let report: Lint_Place::Lint.Check.Report

                init(_ report: Lint_Place::Lint.Check.Report = `Policy Report`.report()) throws {
                    stage = try Stage()
                    self.report = report
                }

                var root: Swift.String { "\(stage.root)/lens" }

                static func made(
                    _ report: Lint_Place::Lint.Check.Report = `Policy Report`.report(),
                    class kind: Swift.String = "atom",
                    message: Swift.String = "start"
                ) async throws -> Bench {
                    let bench = try Bench(report)
                    let stage = bench.stage
                    try stage.write(#"{"placement":[{"repository":"rule-codes/lens","class":"\#(kind)"}]}"#, to: "inventory.json")
                    try stage.write(#"{"roles":[]}"#, to: "roles.json")
                    try stage.write("// swift-tools-version: 6.4\n", to: "lens/Package.swift")
                    try stage.write("public enum Lens {}\n", to: "lens/Sources/Lens/Lens.swift")
                    try stage.write("public enum Old {}\n", to: "lens/Sources/Lens/Old.swift")
                    _ = try await stage.repository("lens", origin: "https://github.com/rule-codes/lens")
                    try await bench.git("update-ref", "refs/remotes/origin/main", "HEAD")
                    if message != "start" { try await bench.git("commit", "-q", "--allow-empty", "-m", message) }
                    return bench
                }

                func git(_ arguments: Swift.String...) async throws {
                    let identity = ["-c", "user.name=a", "-c", "user.email=a@example.com", "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false"]
                    let ran = try await Fleet.Application.Sweep.Lint.run(["git", "-C", root] + identity + arguments)
                    guard ran.code == 0 else { throw Fleet.Error.process(ran.err) }
                }

                func client(failing verb: Swift.String, after times: Swift.Int = 0) async throws -> Git.Client {
                    let script = """
                        #!/bin/sh
                        for word; do
                          if [ "$word" = "\(verb)" ]; then
                            echo x >> "$0.count"
                            [ "$(wc -l < "$0.count")" -gt \(times) ] && { echo refused >&2; exit 1; }
                          fi
                        done
                        exec '\(Git.Client.installed)' "$@"

                        """
                    try await stage.program(script, at: "git-\(verb)")
                    return Git.Client(executable: "\(stage.root)/git-\(verb)")
                }

                func prepared(_ setting: Setting) throws(Fleet.Error) -> Setting.Prepared {
                    let subject = try setting.subject()
                    let tool = Fleet.Source.Preparation.Tool(origin: .local, digest: .init(`Policy Report`.digest))
                    let preparation = Fleet.Source.Preparation(
                        policyRevision: Fleet.Source.Policy.current.revision,
                        binding: .package(.init(identity: "another subject", digest: try Fleet.Source.Application.binding(of: subject).digest)),
                        format: .init(executable: "/no/swift-format", tool: tool.digest),
                        lint: .init(executable: "/no/swiftlint", tool: tool),
                        linter: .init(executable: "/no/linter", tool: tool),
                        directory: File.Directory(setting.root),
                        profiles: [:],
                        verifiedProfiles: []
                    )
                    return (subject, preparation)
                }

                func steps(
                    mended: Fleet.Source.Repaired = .init(rewritten: [], declined: []),
                    repaired: Fleet.Source.Repaired = .init(rewritten: [], declined: []),
                    listed: Swift.String = "a rule\n",
                    compare: @escaping @Sendable () throws(Fleet.Error) -> (failing: [Swift.String], notes: [Swift.String]) = { ([], ["ratchet: compared"]) }
                ) -> Steps {
                    @Sendable func ask(_ step: Swift.String) { asked.withLock { $0.append(step) } }
                    @Sendable func names(_ only: Swift.Set<Git.Path>?) -> Swift.String {
                        only.map { $0.map(\.description).sorted().joined(separator: ",") } ?? "all"
                    }
                    return .init(
                        prepare: { setting in
                            { () async throws(Fleet.Error) in
                                ask("prepare")
                                return try self.prepared(setting)
                            }
                        },
                        rules: { _ in
                            { kinds, brief async throws(Fleet.Error) in
                                ask("rules \(kinds.map { "\($0)" }) \(brief)")
                                return listed
                            }
                        },
                        mend: { _ in
                            { _, paths, only, rules async throws(Fleet.Error) in
                                ask("mend \(paths.count) \(names(only)) \(rules.sorted())")
                                return mended
                            }
                        },
                        repair: { _ in
                            { _, only async throws(Fleet.Error) in
                                ask("repair \(names(only))")
                                return repaired
                            }
                        },
                        measure: { _ in
                            { _, only async throws(Fleet.Error) in
                                ask("measure \(names(only))")
                                return self.report
                            }
                        },
                        conformances: { _, files async throws(Fleet.Error) in
                            ask("conformances \(files.joined(separator: ","))")
                            return ""
                        },
                        compare: { _ in
                            { _, _, keeping async throws(Fleet.Error) in
                                ask("compare \(keeping)")
                                return try compare()
                            }
                        }
                    )
                }

                func lint(
                    _ lint: Lint = .init(),
                    git: Git.Client = .init(),
                    stale: Swift.String? = nil,
                    by steps: Steps? = nil
                ) async throws -> Swift.Int32 {
                    var lint = lint
                    lint.inventory = "\(stage.root)/inventory.json"
                    lint.roles = "\(stage.root)/roles.json"
                    return try await lint.outcome(in: root, stale: stale, git: git, by: steps ?? self.steps()) { line in said.withLock { $0.append(line) } }
                }

                var lines: [Swift.String] { said.withLock { $0 } }
                var steps: [Swift.String] { asked.withLock { $0 } }
            }

            @Test
            func `a clean package is measured, compared with its first parent and says that CI would pass`() async throws {
                let bench = try await Bench.made()
                #expect(try await bench.lint(stale: "this rule is old") == 0)
                #expect(bench.steps == ["prepare", "measure all", "compare true"])
                #expect(bench.lines.first == "this rule is old")
                #expect(bench.lines.dropFirst().first == "ratchet: compared")
                #expect(bench.lines.count == 3)
                #expect(bench.lines.last?.hasPrefix("rule codes lint: rule-codes/lens@") == true)
                #expect(bench.lines.last?.hasSuffix(": clean; Quality · source would pass (exit 0)") == true)
            }

            @Test
            func `a working tree with changes says so, and its counts are not kept as the commit's`() async throws {
                let bench = try await Bench.made()
                try bench.stage.write("public enum Lens { case one }\n", to: "lens/Sources/Lens/Lens.swift")
                #expect(try await bench.lint() == 0)
                #expect(bench.steps == ["prepare", "measure all", "compare false"])
                #expect(bench.lines.last?.contains(", working tree: clean") == true)
            }

            @Test
            func `an error finding, a rule over its limit and a long commit message each fail the lint`() async throws {
                let finding = try await Bench.made(`Policy Report`.report(findings: [`Policy Report`.finding(.error)]))
                #expect(try await finding.lint() == 1)
                #expect(finding.lines.last?.contains("1 errors, 0 warnings, 0 notes, 0 rules over their limit") == true)

                let over = try await Bench.made()
                #expect(try await over.lint(by: over.steps { ([" over"], []) }) == 1)
                #expect(over.lines.contains(" over"))
                #expect(over.lines.last?.contains("0 errors, 0 warnings, 0 notes, 1 rules over their limit") == true)

                let message = try await Bench.made(message: Swift.String(repeating: "x", count: 73))
                #expect(try await message.lint() == 1)
                #expect(message.lines.contains { $0.contains("[commit message] its first line is 73 characters") })
            }

            @Test
            func `a baseline that cannot be read leaves the lint unmeasured`() async throws {
                let bench = try await Bench.made()
                let steps = bench.steps { () throws(Fleet.Error) in throw .unmeasured("no network") }
                #expect(try await bench.lint(by: steps) == 2)
                #expect(bench.lines.last?.contains("UNMEASURED") == true)
            }

            @Test
            func `an incomplete report is unmeasured and compared with nothing`() async throws {
                let bench = try await Bench.made(`Policy Report`.report(unmeasured: [.init(code: "malformed-output", detail: "x")]))
                #expect(try await bench.lint() == 2)
                #expect(bench.steps == ["prepare", "measure all"])
            }

            @Test
            func `--changed measures the changed files alone, and --report the whole package`() async throws {
                let bench = try await Bench.made()
                try bench.stage.write("public enum Lens { case one }\n", to: "lens/Sources/Lens/Lens.swift")
                #expect(try await bench.lint(.init(changed: true)) == 0)
                #expect(bench.steps == ["prepare", "measure Sources/Lens/Lens.swift"])
                #expect(bench.lines.last?.contains(", working tree, changed files: clean") == true)

                #expect(try await bench.lint(.init(changed: true, report: "\(bench.stage.root)/report.json")) == 0)
                #expect(bench.steps.last == "measure all")
                let written = try bench.stage.text("report.json")
                #expect(written.hasSuffix("\n"))
                #expect(try Lint.parsed(written).commitment == bench.report.commitment)
            }

            @Test
            func `--changed with no Swift file left to lint asks no tool`() async throws {
                let bench = try await Bench.made()
                #expect(try await bench.lint(.init(changed: true)) == 0)
                #expect(bench.lines.count == 1)
                #expect(bench.lines.last?.contains("no Swift file differs from origin/main") == true)
                try await bench.git("rm", "-q", "Sources/Lens/Old.swift")
                #expect(try await bench.lint(.init(changed: true)) == 0)
                #expect(bench.lines.last?.contains("is left to lint") == true)
                try await bench.git("commit", "-q", "-m", "subject\nno empty line")
                #expect(try await bench.lint(.init(changed: true)) == 1)
                #expect(bench.lines.last?.hasSuffix("1 errors in commit messages (exit 1)") == true)
                #expect(bench.lines.dropLast().last?.contains("[commit message] its second line is not empty") == true)
                #expect(bench.steps.isEmpty)
            }

            @Test(arguments: [true, false])
            func `--changed compiles the hand-written counts, also where it only removes a file`(removes: Swift.Bool) async throws {
                let bench = try await Bench.made()
                try bench.stage.write("import Lens\n", to: "lens/Tests/Allocations/Lens/Lens Tests.swift")
                try await bench.git("add", "--all")
                try await bench.git("commit", "-q", "-m", "counts")
                try await bench.git("update-ref", "refs/remotes/origin/main", "HEAD")
                if removes {
                    try await bench.git("rm", "-q", "Sources/Lens/Old.swift")
                } else {
                    try bench.stage.write("public enum Lens { case one }\n", to: "lens/Sources/Lens/Lens.swift")
                }
                let git = try await bench.client(failing: "merge-base", after: 1)
                #expect(try await bench.lint(.init(changed: true), git: git) == 0)
                #expect(bench.lines.contains { $0.hasPrefix("rule codes lint: hand-written allocation counts: nothing was compiled: ") })
            }

            @Test
            func `the class of a library is not taken from --class`() async throws {
                let bench = try await Bench.made()
                await #expect(throws: Fleet.Error.self) { _ = try await bench.lint(.init(class: "atom")) }
                #expect(bench.steps.isEmpty)
            }

            @Test
            func `--rules prints the rules of the kind asked for and lints nothing`() async throws {
                let bench = try await Bench.made(message: Swift.String(repeating: "x", count: 73))
                #expect(try await bench.lint(.init(rules: true, kind: "test")) == 0)
                #expect(try await bench.lint(.init(rules: true), by: bench.steps(listed: "no line end")) == 0)
                #expect(bench.steps == [#"rules ["test"] false"#, "rules [] false"])
                let ending = "rule codes lint: rule-codes/lens: the rules above are what Quality · source lints with; nothing was linted"
                #expect(bench.lines == ["a rule", ending, "no line end", ending])
            }

            @Test
            func `a fork's own code is measured in the line before the outcome`() async throws {
                let bench = try await Bench.made(class: "fork")
                try bench.stage.write(
                    "// swift-tools-version: 6.4\nimport PackageDescription\nlet package = Package(name: \"lens\", targets: [.target(name: \"Lens\")])\n",
                    to: "lens/Package.swift"
                )
                #expect(try await bench.lint() == 0)
                #expect(bench.lines.first?.contains("cannot read an upstream's default traits") == true)
                let line = try #require(bench.lines.dropLast().last)
                #expect(line == Lint.own(of: bench.root, subject: Swift.String(line.dropFirst("rule codes lint: ".count).prefix { $0 != ":" })))
                #expect(line.hasPrefix("rule codes lint: rule-codes/lens@"))
                #expect(Lint.own(of: "a\0b", subject: "s").hasPrefix("rule codes lint: s: measure: the fork's own code was not measured: "))
            }

            @Test
            func `--fix mends, then repairs, and measures what they left`() async throws {
                let bench = try await Bench.made()
                try bench.stage.write("public enum Lens { case one }\n", to: "lens/Sources/Lens/Lens.swift")
                let mended = Fleet.Source.Repaired(
                    rewritten: [],
                    added: ["Sources/Lens/New.swift"],
                    deleted: ["Sources/Lens/Old.swift"],
                    moved: [.init(from: "Sources/Lens/From.swift", to: "Sources/Lens/To.swift")],
                    declined: []
                )
                let steps = bench.steps(mended: mended, repaired: .init(rewritten: ["Sources/Lens/Lens.swift"], declined: []))
                #expect(try await bench.lint(.init(fix: true, changed: true, rule: " one , two"), by: steps) == 0)
                let only = "Sources/Lens/Lens.swift,Sources/Lens/New.swift,Sources/Lens/To.swift"
                #expect(
                    bench.steps == [
                        "prepare", #"mend 3 Sources/Lens/Lens.swift ["one", "two"]"#, "prepare", "repair \(only)", "prepare", "measure \(only)",
                    ]
                )
                #expect(bench.lines.contains { $0.contains("moved or removed 2 files and took their old paths out") })
                #expect(bench.lines.contains("rule codes lint: Sources/Lens/Old.swift was committed and the repair changed it: a new change that still has to be committed"))
                #expect(bench.lines.contains("fixed: Sources/Lens/Lens.swift"))
                #expect(bench.lines.last?.contains(", working tree, changed files: clean") == true)
            }

            @Test
            func `--fix that repairs nothing prepares once and keeps no counts`() async throws {
                let bench = try await Bench.made()
                #expect(try await bench.lint(.init(fix: true)) == 0)
                #expect(bench.steps == ["prepare", "mend 3 all []", "repair all", "measure all", "compare false"])
                #expect(bench.lines.last?.contains(", working tree: clean") == true)
            }

            @Test
            func `a checkout that Git cannot read, a folder without a package and a report that does not parse are refused`() async throws {
                let bench = try await Bench.made()
                let git = try await bench.client(failing: "status")
                let unread = await #expect(throws: Fleet.Error.self) { _ = try await bench.lint(git: git) }
                #expect(unread.map { "\($0)".hasPrefix("cannot read the Git checkout at \(bench.root): ") } == true)
                let bare = #expect(throws: Fleet.Error.self) { _ = try Lint.root(at: bench.stage.root) }
                #expect(bare == .configuration("run it in a package directory; \(bench.stage.root) has no Package.swift"))
                let gone = #expect(throws: Fleet.Error.self) { _ = try Lint.root(at: "\(bench.root)/gone") }
                #expect(gone.map { "\($0)".hasPrefix("cannot resolve \(bench.root)/gone: ") } == true)
                let torn = #expect(throws: Fleet.Error.self) { _ = try Lint.parsed("{") }
                #expect(torn.map { "\($0)".hasPrefix("source report serialization did not parse: ") } == true)
            }

            @Test
            func `the pinned steps refuse a preparation of another package, and the counts are kept only when asked`() async throws {
                let stage = try Stage()
                let root = stage.root
                await #expect(processExitsWith: .success) { [root = root as Swift.String] in
                    try await Fleet.Policy.$current.withValue(.tested) {
                        try Stage.enter(root, ["XDG_CACHE_HOME": "\(root)/cache"])
                        let bench = try await Bench.made()
                        let origin = try Bench()
                        try origin.stage.write("", to: "rule-codes/lens.git/a")
                        let head = try await origin.stage.repository("rule-codes/lens.git")
                        let redirect = ["COUNT": "1", "KEY_0": "url.file://\(origin.stage.root)/.insteadOf", "VALUE_0": "https://github.com/"]
                        for (name, value) in redirect { try Environment.write("GIT_CONFIG_\(name)", to: value) }
                        let setting = try Lint.Setting(
                            at: Fleet.Application.Compose.path(bench.root),
                            origin: .init(owner: "rule-codes", name: "lens"),
                            revision: head,
                            inventory: .init(rows: []),
                            roles: .init(),
                            git: Git.Client()
                        )
                        let prepared = try bench.prepared(setting)
                        let steps = Lint.Steps.pinned
                        func refused(_ step: () async throws(Fleet.Error) -> Swift.Void) async -> Swift.Bool {
                            do throws(Fleet.Error) { try await step() } catch { return "\(error)".contains("source preparation is for another subject") }
                            return false
                        }
                        #expect(await refused { () async throws(Fleet.Error) in _ = try await steps.mend(setting)(prepared, [], nil, []) })
                        #expect(await refused { () async throws(Fleet.Error) in _ = try await steps.repair(setting)(prepared, nil) })
                        let report = try await steps.measure(setting)(prepared, nil)
                        #expect(Lint_Place::Lint.Check.Report.Status(report, expected: report.commitment) == .unmeasured)
                        let told = ["ratchet: rule-codes/lens has no earlier commit to compare with"]
                        #expect(try await steps.compare(setting)(report, prepared, false).notes == told)
                        #expect(!File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/cache")))
                        #expect(try await steps.compare(setting)(report, prepared, true).notes == told)
                        #expect(try Fleet.Application.Sweep.Graph.entries(of: "\(root)/cache/rule/source-tools/counts").count == 1)
                        try Environment.write("PATH", to: "/no")
                        await #expect(throws: Fleet.Error.self) { _ = try await steps.prepare(setting)() }
                        await #expect(throws: Fleet.Error.self) { _ = try await steps.rules(setting)([], false) }
                    }
                }
            }

            @Test
            func `with tools that find nothing, the pinned steps mend and repair nothing and print the linter's rules`() async throws {
                let bench = try await Bench.made()
                let stage = bench.stage
                var tools: [Swift.String: Fleet.Source.Preparation.Tool] = [:]
                for (name, body) in [("swift-format", "exit 0"), ("swiftlint", "echo '[]'"), ("linter", "echo \"$*\"")] {
                    let text = "#!/bin/sh\n\(body)\n"
                    try await stage.program(text, at: "tools/\(name)")
                    tools[name] = .init(origin: .local, digest: .init(NIST.FIPS.`180`.SHA256.digest(text.utf8.map(Byte.init(_:))).hex))
                }
                let policy = Fleet.Source.Policy.current
                let documents = [policy.format.document, policy.format.repair, policy.lint.document]
                for document in documents { try stage.write(document.contents, to: "tools/\(document.path)") }
                for bundle in policy.bundles {
                    let document = policy.linter(bundle: bundle, rules: bundle.rules)
                    try stage.write(document.contents, to: "tools/\(bundle.token)-\(document.path)")
                }
                let folder = "\(stage.root)/tools"
                let (format, lint, linter) = (try #require(tools["swift-format"]), try #require(tools["swiftlint"]), try #require(tools["linter"]))
                let setting = try Lint.Setting(
                    at: Fleet.Application.Compose.path(bench.root),
                    origin: .init(owner: "rule-codes", name: "lens"),
                    revision: try Git.Client().head(at: Fleet.Application.Compose.path(bench.root)).description,
                    inventory: .init(rows: []),
                    roles: .init(),
                    git: Git.Client(),
                    preparing: { _ in
                        { subject, _, _, _, _ throws(Fleet.Error) in
                            .init(
                                policyRevision: policy.revision,
                                binding: .package(try Fleet.Source.Application.binding(of: subject)),
                                format: .init(executable: "\(folder)/swift-format", tool: format.digest),
                                lint: .init(executable: "\(folder)/swiftlint", tool: lint),
                                linter: .init(executable: "\(folder)/linter", tool: linter),
                                directory: File.Directory(try Fleet.Application.Compose.path(folder)),
                                profiles: [:],
                                verifiedProfiles: policy.bundles.map(\.token)
                            )
                        }
                    }
                )
                let steps = Lint.Steps.pinned
                #expect(try await steps.rules(setting)([.test], true) == "--catalog rule test brief\n")
                #expect(try await steps.rules(setting)([], false) == "--catalog rule\n")
                let prepared = try await steps.prepare(setting)()
                #expect(try await steps.repair(setting)(prepared, nil) == .init(rewritten: [], declined: []))
                let mended = try await steps.mend(setting)(prepared, ["Package.swift", "Sources/Lens/Lens.swift", "Sources/Lens/Old.swift"], [], ["comment in source"])
                #expect(!mended.changed)
            }

            @Test
            func `an added function is looked up in census, and a census that does not answer fails no lint`() async throws {
                let stage = try Stage()
                let root = stage.root
                try stage.tool("curl", "echo 'curl: (22) 404' >&2; exit 22")
                await #expect(processExitsWith: .success) { [root = root as Swift.String] in
                    try await Fleet.Policy.$current.withValue(.tested) {
                        try Stage.enter(root)
                        let bench = try await Bench.made()
                        let resolved = Fleet.Application.Lint.Lower.Test.resolved
                        try bench.stage.write(resolved, to: "lens/Package.resolved")
                        try bench.stage.write(Fleet.Application.Lint.Lower.Test.added, to: "lens/Sources/Lens/Added.swift")
                        #expect(try await bench.lint() == 0)
                        #expect(bench.lines.contains { $0.hasPrefix("rule codes lint: compare with lower packages: nothing was compared: UNMEASURED: census did not answer: ") })
                    }
                }
            }

            @Test
            func `--rule without --fix is refused, and its names lose the white space around them`() {
                #expect(throws: Fleet.Error.configuration("--rule goes with --fix")) { try Lint.named("a", fix: false, rules: false) }
                #expect(throws: Fleet.Error.configuration("--rule goes with --fix")) { try Lint.named("a", fix: true, rules: true) }
                #expect(throws: Never.self) { try Lint.named("", fix: false, rules: true) }
            }

            @Test
            func `what was compared counts as notes`() {
                let report = `Policy Report`.report()
                let lines = Lint.lines(report, root: "/r", overruns: [], compared: ["a: note: b", "c: note: d"], subject: "s", exitCode: 0)
                #expect(lines.suffix(3).first == "a: note: b")
                #expect(lines.last == "rule codes lint: s: 0 errors, 0 warnings, 2 notes, 0 rules over their limit; Quality · source would pass (exit 0)")
            }

            @Test
            func `findings stand by severity, then file, then place, then the rule that found them`() {
                func found(_ error: Swift.Bool, _ file: Swift.String, line: Swift.Int, _ text: Swift.String) -> Lint.Found {
                    (error, file, `Policy Report`.finding(.error, line: line).diagnostic, text)
                }
                let sorted = [
                    found(false, "A", line: 9, "1"), found(false, "B", line: 1, "2"), found(true, "A", line: 1, "3"), found(true, "A", line: 2, "4"),
                    found(true, "A", line: 2, "5"), found(true, "B", line: 1, "6"),
                ]
                #expect(Lint.ordered(sorted.reversed()).map(\.text) == ["1", "2", "3", "4", "5", "6"])
            }

            @Test
            func `a finding is named by its path under the root, or by its file's name when it has no path`() {
                func file(_ path: Swift.String?, under root: Swift.String) -> Swift.String {
                    let finding = Lint_Place::Lint.Check.Finding(
                        rule: `Policy Report`.rule,
                        diagnostic: .init(
                            location: .init(fileID: "M/A.swift", filePath: path.flatMap { File.Path(checking: $0) }, line: 1, column: 1),
                            severity: .error,
                            identifier: "r",
                            message: "m"
                        ),
                        repair: .automatic
                    )
                    return Lint.file(of: finding, under: root)
                }
                #expect(file("/r/A.swift", under: "/r") == "A.swift")
                #expect(file("/r/A.swift", under: "/r/") == "A.swift")
                #expect(file("/rest/A.swift", under: "/r") == "/rest/A.swift")
                #expect(file(nil, under: "/r") == "M/A.swift")
            }

            @Test
            func `the folder of a package is its path under the checkout, and none for the checkout itself or another`() {
                #expect(Lint.folder(of: "/r/app/", in: "/r/") == "app/")
                #expect(Lint.folder(of: "/r/", in: "/r").isEmpty)
                #expect(Lint.folder(of: "/rest/app", in: "/r").isEmpty)
            }

            @Test
            func `rule codes lint ends with the lint's exit status, and with 2 when it cannot lint`() async throws {
                let bench = try await Bench.made()
                let clean = try await bench.stage.run("lint", "--changed", in: "lens")
                #expect(clean.out.contains("no Swift file differs from origin/main"))
                #expect(clean.err.isEmpty)
                let bare = try await bench.stage.run("lint", exit: 2)
                #expect(bare.out.isEmpty)
                #expect(bare.err == "rule codes lint: run it in a package directory; \(bench.stage.root) has no Package.swift\n")
            }
        }
    }
#endif
