#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import JSON
    import NIST_FIPS_180
    import Process
    import Fleet
    import Fleet_Policy
    import Fleet_Composition
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Synchronization
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension `Fleet.Application.Release Tests` {
        @Suite(.instance, .hang) struct Commands {
            typealias Outer = `Fleet.Application.Release Tests`

            static func fixture(_ body: (_ stage: Fleet.Application.Stage, _ root: Swift.String, _ copies: Swift.String) async throws -> Void) async throws {
                try await Outer.release { root, copies in try await body(try Fleet.Application.Stage(), root, copies) }
            }

            static func list(_ entries: [Sweep::Sweep.List.Entry], in root: Swift.String) throws {
                try Fleet.Application.Compose.write(try Sweep::Sweep.List(entries).text, at: "\(root)/list.json")
            }

            static func entries(in root: Swift.String) throws -> [Sweep::Sweep.List.Entry] { try Release.list(at: "\(root)/list.json").entries }

            static func change(_ name: Swift.String, in root: Swift.String, _ files: [Swift.String: Swift.String]) async throws {
                let folder = "\(root)/site/rule-codes/\(name)"
                for (file, text) in files {
                    if let end = file.lastIndex(of: "/") { try Fleet.Application.Compose.make("\(folder)/\(file[..<end])") }
                    try Fleet.Application.Compose.write(text, at: "\(folder)/\(file)")
                }
                let sha = try await Script.commit(in: "\(folder)")
                let entries = try Self.entries(in: root).map { entry in
                    entry.name == name
                        ? try Sweep::Sweep.List.Entry(json: .object([("name", .string(name)), ("sha", .string(sha)), ("role", .string("row")), ("version", .string("0.1.0"))])) : entry
                }
                try Self.list(entries, in: root)
            }

            static func entry(_ entry: Sweep::Sweep.List.Entry, role: Sweep::Sweep.List.Role, isVersioned: Swift.Bool = true) -> Sweep::Sweep.List.Entry {
                .init(name: entry.name, commit: entry.commit, role: role, version: isVersioned ? entry.version : nil)
            }

            static func ready(_ list: Sweep::Sweep.List, in root: Swift.String) throws {
                let rows = list.repositories.map { "{\"repository\": \"rule-codes/\($0.name)\", \"head\": \"\($0.commit)\", \"ready\": true, \"missing\": []}" }
                try Fleet.Application.Compose.write("[\(rows.joined(separator: ","))]", at: "\(root)/ready.json")
            }

            @Test
            func `check accepts the rows of a list, copy makes their repositories, plan orders them and make tags them`() async throws {
                try await Self.fixture { stage, root, copies in
                    let site = ["--site", "\(root)/site"]
                    let list = try Release.list(at: "\(root)/list.json")
                    let checked = try await stage.run(["release", "check", "--list", "\(root)/list.json", "--into", "\(root)/checked"] + site)
                    #expect(checked.out == "low 0.1.0\taccepted\nmiddle 0.1.0\taccepted\ntop 0.1.0\taccepted\naccepted 3, refused 0\n")

                    let copied = try await stage.run(["release", "copy", "--list", "\(root)/list.json", "--into", "\(root)/copied"] + site)
                    #expect(copied.out == "copied 3, refused 0, in \(root)/copied/copies\n")
                    for entry in list.entries {
                        let copy = "\(root)/copied/copies/rule-codes/\(entry.name)"
                        #expect(try await Release.Derived.git(["-C", copy, "rev-parse", "main"]) == entry.commit.description)
                        #expect(try await Release.Derived.git(["-C", copy, "rev-parse", "0.1.0^"]) == entry.commit.description)
                        #expect(try await Release.Derived.git(["-C", copy, "show", "0.1.0:README.md"]).contains(".upToNextMinor(from: \"0.1.0\")"))
                    }

                    try Self.ready(list, in: root)
                    let sources = ["--list", "\(root)/list.json", "--measured", "\(root)/list.json", "--ready", "\(root)/ready.json", "--into", "\(root)/planned"]
                    let planned = try await stage.run(["release", "plan"] + sources + site)
                    let lines = zip(1..., list.entries).map { "\($0)\t\($1.name)\t0.1.0\t\($1.commit)\n" }
                    #expect(planned.out == lines.joined() + "3 tags, of the list \(list.digest.hex), in \(root)/planned/plan.json\n")

                    let make = ["release", "make", "--into", "\(root)/planned", "--remote", copies]
                    #expect(try await stage.run(make).out == "made 3 tags, 0 were there\n")
                    #expect(try await stage.run(make).out == "made 0 tags, 3 were there\n")
                    let elsewhere = ["GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "url.https://example.invalid/.insteadOf", "GIT_CONFIG_VALUE_0": copies]
                    #expect(try await stage.run(make, exit: 2, environment: elsewhere).err.contains("--remote is a directory of bare repositories on this machine"))
                }
            }

            @Test
            func `a second copy into one folder starts afresh`() async throws {
                try await Self.fixture { _, root, _ in
                    let copy = Release.Copy(list: "\(root)/list.json", into: "\(root)/copied", site: "\(root)/site")
                    #expect(try await copy.copied())
                    try Fleet.Application.Compose.make("\(root)/copied/copies/rule-codes/gone")
                    try await Self.change("low", in: root, ["Sources/low_module/low_module.swift": "public let low = 2\n"])
                    #expect(try await copy.copied())
                    #expect(try Fleet.Application.Sweep.Graph.entries(of: "\(root)/copied/copies/rule-codes").sorted() == ["low", "middle", "top"])
                    let sha = try #require(try Self.entries(in: root).first).commit.description
                    #expect(try await Release.Derived.git(["-C", "\(root)/copied/copies/rule-codes/low", "rev-parse", "0.1.0^"]) == sha)
                }
            }

            @Test
            func `a refused row is named, is not copied and stops the plan, and the rest goes on`() async throws {
                try await Self.fixture { stage, root, _ in
                    try await Self.change("middle", in: root, ["README.md": "# middle\n"])
                    try await Self.change("top", in: root, ["README.md": "# top\n"])
                    let arguments = ["--list", "\(root)/list.json", "--into", "\(root)/out", "--site", "\(root)/site"]
                    func reason(_ name: Swift.String) -> Swift.String { "the README of rule-codes/\(name) has no section ## Install" }
                    let checked = try await stage.run(["release", "check"] + arguments, exit: 1)
                    #expect(checked.out == "low 0.1.0\taccepted\nmiddle 0.1.0\trefused\t\(reason("middle"))\ntop 0.1.0\trefused\t\(reason("top"))\naccepted 1, refused 2\n")
                    let copied = try await stage.run(["release", "copy"] + arguments, exit: 1)
                    #expect(copied.out == "middle\tnot copied\t\(reason("middle"))\ntop\tnot copied\t\(reason("top"))\ncopied 1, refused 2, in \(root)/out/copies\n")
                    #expect(try Fleet.Application.Sweep.Graph.entries(of: "\(root)/out/copies/rule-codes") == ["low"])
                    try Self.ready(try Release.list(at: "\(root)/list.json"), in: root)
                    try Fleet.Application.Compose.write("[]", at: "\(root)/out/plan.json")
                    let more = ["--measured", "\(root)/list.json", "--ready", "\(root)/ready.json"]
                    let planned = try await stage.run(["release", "plan"] + arguments + more, exit: 1)
                    #expect(planned.out == "middle: \(reason("middle"))\ntop: \(reason("top"))\nthe release may not start, for 2 reasons\n")
                    #expect(!File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/out/plan.json")))
                    try Fleet.Application.Compose.write("[]", at: "\(root)/ready.json")
                    let unready = try await stage.run(["release", "plan"] + arguments + more, exit: 1)
                    #expect(unready.out == ["low", "middle", "top"].map { "\($0): census: no reading of rule-codes/\($0)\n" }.joined() + "the release may not start, for 3 reasons\n")
                }
            }

            @Test
            func `each command says what it lacks, with the exit status 2`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("none", "")
                for name in ["check", "copy"] {
                    #expect(try await stage.run("release", name, exit: 2).err == "rule codes release \(name): give --list, the list of commits as rule codes tag writes it (snapshot.json)\n")
                }
                #expect(try await stage.run("release", "plan", exit: 2).err == "rule codes release plan: give --measured, the list the sweeps measured\n")
                #expect(try await stage.run("release", "make", exit: 2).err.hasPrefix("rule codes release make: --remote is a directory of bare repositories on this machine, not \"\""))
                #expect(try await stage.run("release", "next", "--catalogue", "none.json", exit: 2).err.hasPrefix("rule codes release next: "))
                try stage.write("", to: "file")
                #expect(try await stage.run("release", "try", "--copies", "file", exit: 2).err.hasPrefix("rule codes release try: "))
            }

            @Test
            func `a row takes only what the list releases, and a released one counts`() async throws {
                try await Self.fixture { _, root, _ in
                    let entries = try Self.entries(in: root)
                    func derived(_ role: Sweep::Sweep.List.Role?) async throws -> Release.Derived {
                        let changed = entries.compactMap { entry in entry.name == "low" ? role.map { Self.entry(entry, role: $0) } : entry }
                        return try await Release.Derived(try .init(changed), in: "\(root)/derived", site: "\(root)/site", deriving: false)
                    }
                    let released = try await derived(.released)
                    #expect(released.refusals.isEmpty)
                    #expect(released.steps.map(\.name) == ["middle", "top"])
                    #expect(released.steps.allSatisfy { $0.release == $0.sha })
                    for role in [nil, Sweep::Sweep.List.Role.outside] {
                        let refused = try await derived(role)
                        #expect(refused.refusals.keys.sorted() == ["middle"])
                        #expect(refused.refusals["middle"]?.last == "it takes low, and the list releases none of them")
                    }
                }
            }

            @Test
            func `a list no release can be made of is refused`() async throws {
                try await Self.fixture { _, root, _ in
                    let low = try #require(try Self.entries(in: root).first)
                    func message(_ entry: Sweep::Sweep.List.Entry) async -> Swift.String {
                        do throws(Fleet::Fleet.Error) { return "\(try await Release.Derived(try .init(listing: [entry]), in: "\(root)/derived", site: "\(root)/site").steps)" } catch {
                            return "\(error)"
                        }
                    }
                    #expect(await message(Self.entry(low, role: .row, isVersioned: false)) == "the list gives low no version")
                    #expect(await message(.init(name: "other/low", commit: low.commit, role: .row, version: low.version)) == "other/low is not of rule-codes")
                    try await Self.change("low", in: root, ["Package.swift": "no manifest\n"])
                    #expect(await message(try #require(try Self.entries(in: root).first)).contains("cannot read the manifest of "))
                    #expect(throws: Fleet::Fleet.Error.configuration("these take one another: a, b")) {
                        try Release.Derived.order(["a", "b", "c"], takes: ["a": ["b"], "b": ["a"]])
                    }
                }
            }

            @Test
            func `a package without a library keeps its files, and a manifest under Tests names the versions too`() async throws {
                try await Self.fixture { _, root, _ in
                    let plain = "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"low\", targets: [.target(name: \"low_module\")])\n"
                    try await Self.change("low", in: root, ["Package.swift": plain])
                    let nested =
                        "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"tests\", dependencies: [.package(url: \"https://github.com/rule-codes/low\", branch: \"main\")])\n"
                    try await Self.change("middle", in: root, ["Tests/Package.swift": nested])
                    try await Self.change("top", in: root, ["Tests/Package.swift": nested.replacing("rule-codes/low", with: "rule-codes/absent")])
                    let entries = try Self.entries(in: root)
                    let derived = try await Release.Derived(try .init(entries), in: "\(root)/derived", site: "\(root)/site")
                    #expect(derived.refusals.isEmpty)
                    #expect(derived.steps.first?.release == entries.first?.commit.description)
                    for (name, held) in [("middle", ".upToNextMinor(from: \"0.1.0\")"), ("top", "branch: \"main\"")] {
                        let release = try #require(derived.steps.first { $0.name == name }).release
                        let text = try await Release.Derived.git(["-C", "\(root)/derived/fleet/\(name)", "show", "\(release):Tests/Package.swift"])
                        #expect(text.contains(held))
                    }
                }
            }

            @Test
            func `a run of another plan, an empty plan and a tag that is not there after its push stop the tags`() async throws {
                try await Self.fixture { _, root, copies in
                    try await Outer.plan(in: root)
                    let make = Release.Make(into: root, remote: copies)
                    func message() async -> Swift.String { do throws(Fleet::Fleet.Error) { return "\(try await make.made())" } catch { return "\(error)" } }
                    try await Outer.hook("git update-ref -d refs/tags/0.1.0", in: "\(copies)/rule-codes/low", named: "post-receive")
                    #expect(await message() == "low 0.1.0 was pushed, and \(copies)/rule-codes/low has no such tag")
                    #expect(!File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/made.json")))
                    try Fleet.Application.Compose.write(Release.Step.text([.init(name: "other", version: "0.1.0", sha: "a", release: "b")]), at: "\(root)/made.json")
                    #expect(await message() == "\(root)/made.json is of another plan")
                    try Fleet.Application.Compose.write("{}", at: "\(root)/plan.json")
                    #expect(await message() == "\(root)/plan.json holds no step")
                    try Fleet.Application.Compose.write("[{\"name\": \"low\", \"version\": \"0.1.0\", \"sha\": \"a\"}]", at: "\(root)/plan.json")
                    #expect(await message().hasPrefix("a step lacks its name, version or commit: "))
                }
            }

            @Test
            func `a run that goes on does not move a tag that was put at another commit meanwhile`() async throws {
                try await Self.fixture { _, root, copies in
                    try await Outer.plan(in: root)
                    let steps = try Release.Step.steps(at: "\(root)/plan.json")
                    try Fleet.Application.Compose.write(Release.Step.text(Swift.Array(steps.prefix(1))), at: "\(root)/made.json")
                    let main = try await Release.Derived.git(["-C", "\(copies)/rule-codes/middle", "rev-parse", "main"])
                    _ = try await Release.Derived.git(["-C", "\(copies)/rule-codes/middle", "tag", "0.1.0", "main"])
                    let planned = try #require(steps.first { $0.name == "middle" }).release
                    await #expect(throws: Fleet::Fleet.Error.repository("middle 0.1.0 is there at \(main), and the plan has \(planned): a version is never moved")) {
                        try await Release.Make(into: root, remote: copies).made()
                    }
                    #expect(try await Outer.tag("top", in: copies).isEmpty)
                }
            }

            @Test
            func `a package that the remote does not hold yet is copied from its checkout before the set is built`() async throws {
                try await Self.fixture { _, root, copies in
                    try await Outer.plan(in: root)
                    let steps = try Release.Step.steps(at: "\(root)/plan.json")
                    Fleet.Application.Sweep.remove("\(copies)/rule-codes/top")
                    try await Release.Make.proven(steps, in: root, beside: copies)
                    #expect(try await Outer.tag("top", in: "\(root)/before") == (try #require(steps.last)).release)
                }
            }

            @Test
            func `a remote that stays at its limit is given up after six waits, and a cancelled wait stops the run`() async throws {
                try await Self.fixture { _, root, copies in
                    try await Outer.plan(in: root)
                    try await Outer.hook("echo 'error: 429' >&2; exit 1", in: "\(copies)/rule-codes/low")
                    let make = Release.Make(into: root, remote: copies)
                    let still = Fleet.Application.Stage.Still()
                    await #expect { try await make.made(clock: still) } throws: { "\($0)".hasPrefix("low 0.1.0 was refused: ") }
                    #expect(still.slept.withLock { $0 } == [60, 120, 240, 480, 960, 1920].map { .seconds($0) })
                    await #expect(throws: Fleet::Fleet.Error.process("the wait for low was cancelled")) { try await make.made(clock: Fleet.Application.Stage.Still(isCancelled: true)) }
                    #expect(Release.Make.isLimited("HTTP 429: Too Many Requests"))
                    try await Outer.hook("[ -e limited ] && exit 0; touch limited; echo 'error: 429' >&2; exit 1", in: "\(copies)/rule-codes/low")
                    let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = root as Swift.String, copies = copies as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            let made = try await Release.Make(into: root, remote: copies).made(clock: Fleet.Application.Stage.Still())
                            try #require(made.new == 3)
                        }
                    }
                    let said = Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self)
                    #expect(said.contains("low: the remote's limit is reached; trying again in 60 s\n"))
                }
            }

            @Test
            func `two lists differ in what only one names and in a commit`() throws {
                func list(_ rows: (name: Swift.String, sha: Swift.String)...) throws -> Sweep::Sweep.List {
                    try .init(rows.map { try .init(json: .object([("name", .string($0.name)), ("sha", .string(Swift.String(repeating: $0.sha, count: 40))), ("role", .string("row"))])) })
                }
                let differences = Release.Plan.differences(between: try list(("a", "1"), ("b", "1"), ("C", "1")), and: try list(("a", "1"), ("b", "2"), ("d", "1")))
                #expect(differences.count == 3)
                #expect(differences.first?.hasPrefix("b: the list has {") == true && differences.first?.contains(", and the sweeps measured {") == true)
                #expect(differences.dropFirst() == ["c: the list names it, and the sweeps did not measure it", "d: the sweeps measured it, and the list does not name it"])
            }
        }
    }

    extension `Fleet.Application.Release Tests`.Commands {
        @Suite(.instance, .hang) struct Try {
            static let readme = "# a\n\n## Install\n\n- `.package(url: \"https://github.com/rule-codes/a\", .upToNextMinor(from: \"0.1.0\"))`\n- `.product(name: \"A\", package: \"a\")`\n"

            static func manifest(_ products: Swift.String) -> Swift.String {
                "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"a\", products: [\(products)], targets: [.target(name: \"A\"), .target(name: \"B C\")])\n"
            }

            static func run(_ stage: Fleet.Application.Stage, _ names: Swift.String..., exit code: Swift.Int32, _ more: [Swift.String: Swift.String] = [:]) async throws -> [Swift.String] {
                let real = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "command -v swift"]).out.filter { !$0.isNewline }
                let arguments = ["release", "try", "--copies", "\(stage.root)/copies", "--into", "\(stage.root)/tried", "--timeout", "600"] + names
                let ended = try await stage.run(arguments, exit: code, environment: more.merging(["REAL": real]) { first, _ in first })
                return ended.out.split(separator: "\n").map { line in
                    line.split(separator: "\t").enumerated().map { $0.offset == 2 && $0.element.hasSuffix(" s") ? "s" : "\($0.element)" }.joined(separator: "|")
                }
            }

            @Test
            func `a project made of the lines of a README builds from the copies, alone and all at once`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(Self.manifest(".library(name: \"A\", targets: [\"A\", \"B C\"]), .library(name: \"Pair\", targets: [\"A\", \"B C\"])"), to: "copies/rule-codes/a/Package.swift")
                try stage.write("public let a = 1\n", to: "copies/rule-codes/a/Sources/A/A.swift")
                try stage.write("public let b = 1\n", to: "copies/rule-codes/a/Sources/B C/B.swift")
                try stage.write(Self.readme + "- `.product(name: \"Pair\", package: \"a\")`\n", to: "copies/rule-codes/a/README.md")
                try stage.write("", to: "copies/rule-codes/.hidden")
                _ = try await stage.repository("copies/rule-codes/a", tags: ["0.0.9", "0.1.0"])
                let lines = try await Self.run(stage, exit: 0)
                #expect(lines.dropLast() == ["a|passed|s", "absent version|passed|s", "all at once|passed|s"])
                #expect(lines.last?.hasPrefix("built 3 of 3, ") == true)
                #expect(try stage.text("tried/a.project/Sources/First/main.swift") == "import A\nimport B_C\n\nprint(\"built\")\n")
                #expect(try stage.text("tried/all at once.project/Package.swift").contains("https://github.com/rule-codes/a\""))
                let tried = try JSON.parse(try stage.text("tried/tried.json")).array ?? []
                #expect(tried.map { Swift.String($0["name"]) } == ["a", "absent version", "all at once"])
                #expect(try stage.text("tried/tried.json").split(separator: "}").count { $0.contains("\"seconds\":") && $0.hasSuffix("\"failure\":null") } == 3)
            }

            @Test
            func `a package that resolves and does not compile fails, and a product is imported by the target of its name`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(Self.manifest(".library(name: \"A\", targets: [\"A\", \"B C\"])"), to: "copies/rule-codes/a/Package.swift")
                try stage.write("public let a: Absent = 1\n", to: "copies/rule-codes/a/Sources/A/A.swift")
                try stage.write("public let b = 1\n", to: "copies/rule-codes/a/Sources/B C/B.swift")
                try stage.write(Self.readme, to: "copies/rule-codes/a/README.md")
                _ = try await stage.repository("copies/rule-codes/a", tags: ["0.1.0"])
                let lines = try await Self.run(stage, exit: 1)
                #expect(lines.first?.hasPrefix("a|failed|s|") == true && lines.first?.contains("cannot find type 'Absent' in scope") == true)
                #expect(lines.dropFirst().dropLast() == ["absent version|passed|s", "all at once|passed|s"])
                #expect(try stage.text("tried/a.project/Sources/First/main.swift") == "import A\n\nprint(\"built\")\n")
            }

            @Test
            func `a package fails without a version, without a line that names one and with the errors of its resolution`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", "case \"$PWD\" in */b.project) for n in 1 2 3 4; do echo \"error: no $n\"; done; exit 1;; */c.project) exit 3;; esac")
                for (name, readme, tags) in [
                    ("a", Self.readme.replacing(".upToNextMinor(from: \"0.1.0\")", with: "branch: \"main\""), ["0.1.0"]), ("b", Self.readme, ["0.1.0"]), ("c", Self.readme, ["0.1.0"]),
                    ("d", Self.readme, []),
                    ("e", "# e\n", ["0.1.0"]),
                ] {
                    try stage.write(readme, to: "copies/rule-codes/\(name)/README.md")
                    _ = try await stage.repository("copies/rule-codes/\(name)", tags: tags)
                }
                let lines = try await Self.run(stage, exit: 1)
                #expect(
                    lines.dropLast() == [
                        "a|failed|s|the README's line names no version: .package(url: \"https://github.com/rule-codes/a\", branch: \"main\")",
                        "b|failed|s|error: no 1 | error: no 2 | error: no 3",
                        "c|failed|s|swift package resolve ended \(Process.Status.exited(code: 3))",
                        "d|failed|s|\(stage.root)/copies/rule-codes/d has no version",
                        "e|failed|s|the README has no line a user can copy to take the package",
                        "absent version|failed|s|a project that asks for a 999.0.0: it resolved",
                        "all at once|passed|s",
                    ]
                )
                #expect(lines.last?.hasPrefix("built 1 of 7, ") == true)
                #expect(try await Self.run(stage, "c", exit: 1).count == 4)
            }

            @Test
            func `the whole set fails at the first package whose README has no line that names a version`() async throws {
                let stage = try Fleet.Application.Stage()
                for (name, readme) in [("e", "# e\n"), ("m", Self.readme.replacing(".upToNextMinor(from: \"0.1.0\")", with: "branch: \"main\""))] {
                    try stage.write(readme, to: "copies/rule-codes/\(name)/README.md")
                    _ = try await stage.repository("copies/rule-codes/\(name)", tags: ["0.1.0"])
                }
                let project = Fleet.Application.Release.Try(copies: "\(stage.root)/copies", into: "\(stage.root)/whole", timeout: 600)
                func whole(_ name: Swift.String) async throws -> Swift.String? {
                    try await project.whole([.init(name: name, version: "0.1.0", sha: "a", release: "b")])
                }
                #expect(try await whole("e") == "e: the README has no line a user can copy to take the package")
                #expect(try await whole("m") == "m: the README's line names no version: .package(url: \"https://github.com/rule-codes/a\", branch: \"main\")")
            }

            @Test
            func `no package to try is no failure`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("", to: "copies/rule-codes/.hidden")
                try stage.write("", to: "tried/old")
                #expect(try await Self.run(stage, exit: 0) == ["built 0 of 0, 0 s"])
                #expect(try !stage.exists("tried/old"))
                #expect(try stage.text("tried/tried.json") == "[]\n")
            }
        }
    }
#endif
