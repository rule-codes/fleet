#if Command && !os(Windows)
    import Command
    import File_System
    import Git
    import JSON
    import NIST_FIPS_180
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Standard_Library_Extensions_Test_Support
    import Testing
    import Version

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Sweep.Change Tests` {
        typealias Listings = `Fleet.Application.Sweep.Listing Tests`

        static func lists(in work: Swift.String, also: Swift.String? = nil) async throws -> (before: Fleet::Fleet.Sweep.List, after: Fleet::Fleet.Sweep.List) {
            let entries = try await Listings.list(in: work).entries
            let after = try await Listings.move("leaf", in: work)
            let second = if let also { try await Listings.move(also, in: work).description } else { "" }
            let heads = entries.map { Fleet.Application.Sweep.Heads.Entry(name: $0.repository.name, owner: $0.repository.owner, sha: $0.sha.description) }
            try Fleet.Application.Compose.make("\(work)/work")
            try Fleet.Application.Compose.write(Fleet.Application.Sweep.Heads.text(heads), at: "\(work)/work/heads.json")
            let read = try Fleet.Application.Sweep.heads("\(work)/work/heads.json")
            let nodes = try await Listings.graph(of: read, into: "\(work)/fleet", from: work).values.sorted { $0.name < $1.name }
            try Fleet.Application.Compose.write(JSON.array(nodes.map(\.json)).serialize(), at: "\(work)/work/graph.json")
            var command = Fleet.Application.Sweep.Change()
            command.repository = "rule-codes/leaf"
            command.before = read["leaf"]?.sha ?? ""
            command.after = after.description
            command.work = "\(work)/work"
            command.fleet = "\(work)/fleet"
            if let also { command.also = ["rule-codes/\(also) \(read[also]?.sha ?? "") \(second)"] }
            let lists = try #require(try await command.lists(site: "\(work)/origin"))
            command.repository = "unrelated"
            command.also = []
            #expect(try await command.lists(site: "\(work)/origin") == nil)
            return (lists.before, lists.after)
        }

        @Test(.hang)
        func `the lists of a change hold every dependent as a row and differ in the changed repository alone, and compare judges their records`() async throws {
            let work = try Listings.folder()
            defer { Fleet.Application.Sweep.remove(work) }
            let (before, after) = try await Self.lists(in: work)
            #expect(before.rows.sorted() == ["app", "core"])
            #expect(before.repositories.map(\.name) == ["app", "core", "leaf"])
            #expect(try before.changes(to: after).map(\.after.name) == ["leaf"])
            #expect(before.digest != after.digest)

            let sweeps = "\(work)/sweeps"
            try Fleet.Application.Compose.make("\(sweeps)/lists")
            for list in [before, after] { try Fleet.Application.Compose.write(list.text, at: "\(sweeps)/\(Fleet::Fleet.Sweep.List.file(list.digest))") }
            func record(_ list: Fleet::Fleet.Sweep.List, at time: Swift.String, app: Swift.String, core: Swift.String) throws {
                try Fleet.Application.Compose.make("\(sweeps)/records/linux-probe")
                let results = [("app", app), ("core", core)].map {
                    #"{"name":"\#($0.0)","owner":"rule-codes","state":"\#($0.1)","detail":"d","part":"linux-1","tests":2,"passed":2}"#
                }
                try Fleet.Application.Compose.write(
                    #"{"list":"\#(list.digest.hex)","results":[\#(results.joined(separator: ","))]}"#,
                    at: "\(sweeps)/records/linux-probe/\(time)-1.json"
                )
            }
            var command = Fleet.Application.Sweep.Compare()
            command.before = before.digest.hex
            command.after = after.digest.hex
            command.platforms = ["linux"]
            command.sweeps = sweeps
            try record(before, at: "1", app: "green", core: "green")
            #expect(try command.verdict().comparisons[0].dependents.map(\.outcome) == [.unchecked, .unchecked])

            try record(after, at: "2", app: "green", core: "green")
            let passed = try command.verdict().comparisons[0]
            #expect(passed.passed)
            #expect(passed.name == "leaf")
            let json = try Fleet.Application.Sweep.Compare.json(passed)
            #expect(Swift.Bool(json["passed"]) == true)
            #expect(json["dependents"].array?.count == 2)

            try record(after, at: "3", app: "red", core: "green")
            #expect(try command.verdict().comparisons[0].dependents.map(\.outcome) == [.broken, .passed])
            #expect(try !command.verdict().comparisons[0].passed)
            try record(before, at: "4", app: "red", core: "notrun")
            #expect(try command.verdict().comparisons[0].dependents.map(\.outcome) == [.red, .passed])
            command.platforms = ["linux", "macos"]
            #expect(try !command.verdict().comparisons[0].passed)
        }

        @Test(.hang)
        func `a change in two repositories is one pair of lists, and compare answers for each with the whole set`() async throws {
            let work = try Listings.folder()
            defer { Fleet.Application.Sweep.remove(work) }
            let (before, after) = try await Self.lists(in: work, also: "core")
            #expect(before.rows.sorted() == ["app", "core"])
            #expect(try before.changes(to: after).map(\.after.name) == ["core", "leaf"])
            let sweeps = "\(work)/sweeps"
            try Fleet.Application.Compose.make("\(sweeps)/lists")
            for list in [before, after] { try Fleet.Application.Compose.write(list.text, at: "\(sweeps)/\(Fleet::Fleet.Sweep.List.file(list.digest))") }
            var command = Fleet.Application.Sweep.Compare()
            command.before = before.digest.hex
            command.after = after.digest.hex
            command.platforms = ["linux"]
            command.sweeps = sweeps
            let comparisons = try command.verdict().comparisons
            #expect(comparisons.map(\.name) == ["core", "leaf"])
            #expect(comparisons.map { $0.dependents.map(\.name).sorted() } == [["app", "core"], ["app", "core"]])
            let json = try Fleet.Application.Sweep.Compare.json(comparisons[0], together: comparisons)
            #expect(json["together"].array?.map { Swift.String($0["repository"]) } == ["rule-codes/core", "rule-codes/leaf"])
        }

        @Test(.hang)
        func `changes measured together are one pair of lists, and each has the dependents of its own repositories`() async throws {
            let work = try Listings.folder()
            defer { Fleet.Application.Sweep.remove(work) }
            typealias Outside = Fleet.Application.Sweep.Outside.Test
            typealias Pinned = `Fleet.Application.Sweep.Pinned Tests`
            let origin = "\(work)/origin/rule-codes"
            func fleet(_ name: Swift.String) -> Swift.String { ".package(url: \"https://github.com/rule-codes/\(name)\", branch: \"main\")" }
            func move(_ name: Swift.String, to value: Swift.Int, at seconds: Swift.Int) async throws -> Swift.String {
                try Fleet.Application.Compose.write("public let \(name) = \(value)\n", at: "\(origin)/\(name)/Sources/\(name)_module/\(name)_module.swift")
                _ = try await Pinned.commit(in: "\(origin)/\(name)")
                _ = try await Pinned.run(
                    ["env", "GIT_COMMITTER_DATE=\(seconds) +0000", "git", "-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "--quiet", "--amend", "--no-edit"],
                    in: "\(origin)/\(name)"
                )
                return try await Pinned.run(["git", "rev-parse", "HEAD"], in: "\(origin)/\(name)").filter { !$0.isWhitespace }
            }
            let side = try await Outside.package("side", taking: [], in: origin)
            let leaf = try await Outside.package("leaf", taking: [], in: origin)
            let core = try await Outside.package("core", taking: [fleet("leaf")], in: origin)
            let web = try await Outside.package("web", taking: [fleet("side")], in: origin)
            let first = try await move("leaf", to: 2, at: 4_000_000_000)
            let sided = try await move("side", to: 2, at: 4_000_000_100)
            let second = try await move("leaf", to: 3, at: 4_000_000_200)
            let heads = [("core", core), ("leaf", second), ("side", sided), ("web", web)]
            try Fleet.Application.Compose.write(Fleet.Application.Sweep.Heads.text(heads.map { .init(name: $0.0, owner: "rule-codes", sha: $0.1) }), at: "\(work)/heads.json")
            try Fleet.Application.Compose.write(
                #"[{"name": "core", "deps": ["leaf"]}, {"name": "leaf"}, {"name": "side"}, {"name": "web", "deps": ["side"]}]"#,
                at: "\(work)/graph.json"
            )
            var command = Fleet.Application.Sweep.Change()
            command.repository = "leaf"
            (command.before, command.after) = (first, second)
            command.others = ["rule-codes/side \(side) \(sided)", "leaf \(leaf) \(first)"]
            (command.work, command.fleet) = (work, "\(work)/fleet")
            let lists = try #require(try await command.lists(site: "\(work)/origin"))
            #expect(lists.before.rows.sorted() == ["core", "web"])
            let moved = try lists.before.changes(to: lists.after)
            #expect(moved.map(\.before.sha.description) == [leaf, side])
            #expect(moved.map(\.after.sha.description) == [second, sided])
            #expect(lists.changes.changes.map { $0.moves.map(\.after.description) } == [[first], [sided], [second]])
            #expect(lists.changes.changes.map(\.dependents) == [["core"], ["web"], ["core"]])
            command.others = ["leaf \(leaf)"]
            await #expect(throws: Fleet::Fleet.Error.self) { try await command.lists(site: "\(work)/origin") }
        }

        @Test func `two lists that differ in no repository, or name others, are no change`() throws {
            let commits = try ["1", "2"].map { try #require(Git.Object.ID(rawValue: Swift.String(repeating: $0, count: 40))) }
            func list(_ leaf: Swift.Int, _ core: Swift.Int, name: Swift.String = "core") throws -> Fleet::Fleet.Sweep.List {
                try .init([
                    .init(name: "app", sha: commits[0], role: .row), .init(name: name, sha: commits[core], role: .outside),
                    .init(name: "leaf", sha: commits[leaf], role: .outside),
                ])
            }
            #expect(try list(0, 0).changes(to: list(1, 0)).map(\.before.name) == ["leaf"])
            #expect(try list(0, 0).changes(to: list(1, 1)).map(\.before.name) == ["core", "leaf"])
            #expect(throws: Fleet::Fleet.Error.self) { try list(0, 0).changes(to: list(0, 0)) }
            #expect(throws: Fleet::Fleet.Error.self) { try list(0, 0).changes(to: list(1, 0, name: "dart")) }
        }

        @Test
        func `each option names its folder or commit`() throws {
            let options = ["leaf", "--before", "b", "--after", "a", "--work", "w", "--fleet", "f", "--sweeps", "s", "--also", "x 1 2", "--also", "y 3 4", "--other", "z 5 6, v 7 8"]
            let command = try Command.parse(Fleet.Application.Sweep.Change.self, from: options, initial: .init())
            #expect([command.repository, command.before, command.after, command.work, command.fleet, command.sweeps] == ["leaf", "b", "a", "w", "f", "s"])
            #expect(command.also == ["x 1 2", "y 3 4"])
            #expect(command.others == ["z 5 6, v 7 8"])
        }

        @Test(.hang)
        func `the two lists are kept by their digests, with a dependent that cannot be read as a row, and one that takes a package by its former name`() async throws {
            let stage = try Fleet.Application.Stage()
            var heads: [Swift.String] = []
            typealias Outside = Fleet.Application.Sweep.Outside.Test
            try await Outside.release("1.0.0", of: "log", in: "\(stage.root)/origin/acme")
            try await Outside.release("1.0.0", of: "codec", in: "\(stage.root)/origin/acme")
            let held = try await `Fleet.Application.Sweep.Pinned Tests`.run(["git", "rev-parse", "HEAD"], in: "\(stage.root)/origin/acme/codec")
            func fleet(_ name: Swift.String) -> Swift.String { ".package(url: \"https://github.com/rule-codes/\(name)\", branch: \"main\")" }
            let taken = [
                ("app", [fleet("old-core"), fleet("side")]),
                (
                    "core",
                    [fleet("leaf"), ".package(url: \"file://\(stage.root)/origin/acme/log\", from: \"1.0.0\")", ".package(url: \"file://\(stage.root)/origin/acme/codec\", revision: \"\(held)\")"]
                ), ("leaf", []), ("side", []),
            ]
            for (name, dependencies) in taken {
                let sha = try await Outside.package(name, taking: dependencies, in: "\(stage.root)/origin/rule-codes")
                heads.append(#"{"name": "\#(name)", "sha": "\#(sha)", "former": ["rule-codes/old-\#(name)"]}"#)
            }
            let zeroes = Swift.String(repeating: "0", count: 40)
            heads.append(#"{"name": "hidden", "sha": "\#(zeroes)", "owner": "rule-works", "unreadable": true}"#)
            try stage.write("[\(heads.joined(separator: ","))]", to: "work/heads.json")
            try stage.write(
                """
                [{"name": "app", "nested": ["core"], "deps": ["side"]}, {"name": "side"}, {"name": "core", "deps": ["leaf"]}, {"name": "hidden", "deps": ["core", "unlisted"]}, {"name": "leaf"}]
                """,
                to: "work/graph.json"
            )
            let before = try Fleet.Application.Sweep.heads("\(stage.root)/work/heads.json")["leaf"]?.sha ?? ""
            let after = try await Listings.move("leaf", in: stage.root).description
            func run(_ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(["sweep", "change"] + options, exit: code, environment: stage.redirected)
            }

            let ended = try await run("leaf", "--before", before, "--after", after)
            let lines = ended.out.split(separator: "\n").map(Swift.String.init)
            #expect(lines.first == "dependents: app, core, hidden")
            #expect(lines.last == "dependents=3")
            let digests = lines.dropFirst().prefix(2).compactMap { $0.split(separator: "=").last.map(Swift.String.init) }
            #expect(lines.dropFirst().prefix(2).map { $0.prefix { $0 != "=" } } == ["before", "after"])
            for (digest, sha) in zip(digests, [before, after]) {
                let list = try Fleet::Fleet.Sweep.List(json: stage.text("work/sweeps/lists/\(digest).json"))
                #expect(list.digest.hex == digest)
                #expect(list.entries.first { $0.name == "leaf" }?.sha.description == sha)
                #expect(list.entries.first { $0.name == "rule-works/hidden" }?.role == .row)
                #expect(list.entries.first { $0.name == "side" }?.role == .outside)
                #expect(list.entries.first { $0.name == "acme/log" }?.version?.description == "1.0.0")
                let codec = list.entries.first { $0.name == "acme/codec" }
                #expect(codec?.sha.description == held)
                #expect(codec?.version == nil)
            }

            #expect(try await run("app", "--before", before, "--after", after).out == "no package takes app\nbefore=\nafter=\ndependents=0\n")
            let answer = try JSON.parse(stage.text("work/sweeps/comparisons/app-\(before.prefix(12))-\(after.prefix(12)).json"))
            #expect(answer["dependents"].array?.isEmpty == true)
            #expect(Swift.String(answer["name"]) == "app")
            #expect(Swift.String(answer["before"]) == before)
            #expect(Swift.String(answer["after"]) == after)
            #expect(Swift.Bool(answer["passed"]) == true)
            #expect(try await run("leaf", "--before", before, "--after", before, exit: 2).err.contains("--before and --after of leaf are one commit"))
            for (also, reason) in [("core \(before)", "--also \"core \(before)\" is not"), ("rule-codes/leaf \(after) \(before)", "leaf is changed twice"), ("core 1 1", "of core are one commit")] {
                #expect(try await run("leaf", "--before", before, "--after", after, "--also", also, exit: 2).err.contains(reason))
            }
            for name in ["gone", "acme/leaf", "/"] {
                #expect(try await run(name, "--before", before, "--after", after, exit: 2).err.contains("the heads hold no repository \(name)"))
            }
        }

        @Test(.hang)
        func `a former name that only the commit before the change writes is asked for, and composed as the present one`() async throws {
            let work = try Listings.folder()
            defer { Fleet.Application.Sweep.remove(work) }
            typealias Outside = Fleet.Application.Sweep.Outside.Test
            let origin = "\(work)/origin/rule-codes"
            func fleet(_ name: Swift.String) -> Swift.String { ".package(url: \"https://github.com/rule-codes/\(name)\", branch: \"main\")" }
            let core = try await Outside.package("core", taking: [], in: origin)
            _ = try await Outside.package("leaf", taking: [fleet("core")], in: origin)
            let manifest = "\(origin)/leaf/Package.swift"
            let present = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(manifest))
            let former = present.replacing("rule-codes/core\"", with: "rule-codes/old-core\"").replacing("package: \"core\"", with: "package: \"old-core\"")
            #expect(former != present)
            try Fleet.Application.Compose.write(former, at: manifest)
            let before = try await `Fleet.Application.Sweep.Pinned Tests`.commit(in: "\(origin)/leaf")
            try Fleet.Application.Compose.write(present, at: manifest)
            let after = try await `Fleet.Application.Sweep.Pinned Tests`.commit(in: "\(origin)/leaf")
            let app = try await Outside.package("app", taking: [fleet("leaf")], in: origin)
            try Fleet.Application.Compose.write(
                Fleet.Application.Sweep.Heads.text([("app", app), ("core", core), ("leaf", after)].map { .init(name: $0.0, owner: "rule-codes", sha: $0.1) }),
                at: "\(work)/heads.json"
            )
            try Fleet.Application.Compose.write(#"[{"name": "app", "deps": ["leaf"]}, {"name": "core"}, {"name": "leaf", "deps": ["core"]}]"#, at: "\(work)/graph.json")
            var command = Fleet.Application.Sweep.Change()
            command.repository = "leaf"
            command.before = before
            command.after = after
            command.work = work
            command.fleet = "\(work)/fleet"
            let lists = try #require(
                try await command.lists(site: "\(work)/origin") {
                    $0 == "rule-codes/old-core" ? .address("https://github.com/rule-codes/core") : .lost
                }
            )
            #expect(lists.before.repositories.map(\.name) == ["app", "core", "leaf"])
            #expect(lists.before.versions.isEmpty)
        }

        @Test(.hang)
        func `a dependent that asks for a trait the change adds is a row of both lists, with the versions of what it takes from outside`() async throws {
            let work = try Listings.folder()
            defer { Fleet.Application.Sweep.remove(work) }
            typealias Outside = Fleet.Application.Sweep.Outside.Test
            typealias Pinned = `Fleet.Application.Sweep.Pinned Tests`
            let origin = "\(work)/origin/rule-codes"
            func fleet(_ name: Swift.String, traits: Swift.String = "") -> Swift.String {
                ".package(url: \"https://github.com/rule-codes/\(name)\", branch: \"main\"\(traits))"
            }
            try await Outside.release("1.0.0", of: "log", in: "\(work)/origin/acme")
            let before = try await Outside.package("leaf", taking: [], in: origin)
            let manifest = "\(origin)/leaf/Package.swift"
            let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(manifest))
            let traited = text.replacing("dependencies: [],\n", with: "traits: [\"XML\"], dependencies: [],\n")
            #expect(traited != text)
            try Fleet.Application.Compose.write(traited, at: manifest)
            let after = try await Pinned.commit(in: "\(origin)/leaf")
            let asking = try await Outside.package(
                "asking",
                taking: [fleet("leaf", traits: ", traits: [\"XML\"]"), ".package(url: \"file://\(work)/origin/acme/log\", from: \"1.0.0\")"],
                in: origin
            )
            let above = try await Outside.package("above", taking: [fleet("asking")], in: origin)
            let plain = try await Outside.package("plain", taking: [fleet("leaf")], in: origin)
            let heads = [("above", above), ("asking", asking), ("leaf", after), ("plain", plain)]
            try Fleet.Application.Compose.write(
                Fleet.Application.Sweep.Heads.text(heads.map { .init(name: $0.0, owner: "rule-codes", sha: $0.1) }),
                at: "\(work)/heads.json"
            )
            try Fleet.Application.Compose.write(
                #"[{"name": "above", "deps": ["asking"]}, {"name": "asking", "deps": ["leaf"]}, {"name": "leaf"}, {"name": "plain", "deps": ["leaf"]}]"#,
                at: "\(work)/graph.json"
            )
            var command = Fleet.Application.Sweep.Change()
            command.repository = "leaf"
            command.before = before
            command.after = after
            command.work = work
            command.fleet = "\(work)/fleet"
            let lists = try #require(try await command.lists(site: "\(work)/origin"))
            for list in [lists.before, lists.after] {
                #expect(list.rows.sorted() == ["above", "asking", "plain"])
                #expect(list.versions.keys.sorted() == ["acme/log"])
            }
            #expect(try lists.before.changes(to: lists.after).map(\.after.name) == ["leaf"])
        }

        @Test
        func `a changed repository that asks for a trait itself leaves nothing out`() {
            typealias Compose = Fleet.Application.Compose.Test
            let members = [Compose.member("leaf"), Compose.member("app", depending: ["leaf"]), Compose.member("side")]
            func fitting(_ name: Swift.String, keeping names: Swift.Set<Swift.String>) -> [Swift.String]? {
                let text = "error: Trait 'XML' enabled by package '\(name)' (\(name)) is not declared by package 'core' (core)."
                return Fleet.Application.Sweep.Change.fitting(members, after: text, keeping: names)?.map { "\($0.name)" }
            }
            #expect(fitting("leaf", keeping: ["leaf"]) == nil)
            #expect(fitting("leaf", keeping: ["app"]) == nil)
            #expect(fitting("app", keeping: ["leaf"]) == ["leaf", "side"])
            #expect(fitting("leaf", keeping: ["side"]) == ["side"])
            #expect(fitting("other", keeping: ["leaf"]) == nil)
        }

        @Test
        func `a package from outside held by its commit is listed, and one held by a branch or of the fleet is refused`() throws {
            let commit = Swift.String(repeating: "a", count: 40)
            func resolved(_ location: Swift.String, state: Swift.String = "") -> Swift.String {
                #"{"pins":[{"location":"https://github.com/\#(location)","state":{"revision":"\#(commit)"\#(state)}}],"version":3}"#
            }
            let list = try Fleet::Fleet.Sweep.List(try Fleet.Application.Tag.packages(in: resolved("acme/codec")))
            #expect(try Fleet::Fleet.Sweep.List(json: list.text) == list)
            #expect(list.entries.map(\.version) == [nil])
            #expect(list.resolved.contains(commit))
            #expect(!list.resolved.contains("\"version\":\"\""))
            for refused in [resolved("acme/codec", state: #","branch":"main""#), resolved("rule-codes/meta")] {
                #expect(throws: Fleet::Fleet.Error.self) { try Fleet.Application.Tag.packages(in: refused) }
            }
        }

        @Test(.hang)
        func `former names no head lists are asked of GitHub, and each that moved is said in order and composed`() async throws {
            let stage = try Fleet.Application.Stage()
            typealias Outside = Fleet.Application.Sweep.Outside.Test
            let origin = "\(stage.root)/origin/rule-codes"
            func fleet(_ name: Swift.String) -> Swift.String { ".package(url: \"https://github.com/rule-codes/\(name)\", branch: \"main\")" }
            var heads: [Swift.String] = []
            for (name, dependencies) in [("side", []), ("extra", []), ("leaf", [fleet("old-side"), fleet("old-extra")]), ("app", [fleet("leaf")])] {
                let sha = try await Outside.package(name, taking: dependencies, in: origin)
                heads.append(#"{"name": "\#(name)", "sha": "\#(sha)"}"#)
            }
            let before = try await `Fleet.Application.Sweep.Pinned Tests`.run(["git", "rev-parse", "HEAD"], in: "\(origin)/leaf")
            let after = try await `Fleet.Application.Sweep.Listing Tests`.move("leaf", in: stage.root).description
            try stage.write("[\(heads.joined(separator: ","))]", to: "work/heads.json")
            try stage.write(#"[{"name": "side"}, {"name": "extra"}, {"name": "leaf", "deps": ["side", "extra"]}, {"name": "app", "deps": ["leaf"]}]"#, to: "work/graph.json")
            try stage.tool("curl", "case \"$*\" in *old-side*) echo https://github.com/rule-codes/side ;; *old-extra*) echo https://github.com/rule-codes/extra ;; esac")
            let out = try await stage.run(["sweep", "change", "leaf", "--before", before, "--after", after], environment: stage.redirected).out
            #expect(out.hasPrefix("rule-codes/old-extra is now rule-codes/extra\nrule-codes/old-side is now rule-codes/side\ndependents: app\n"))
        }

        @Test
        func `what is resolved without is said by name, with the reason`() async throws {
            let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                typealias Compose = Fleet.Application.Compose.Test
                let text = "error: Trait 'XML' enabled by package 'app' (app) is not declared by package 'core' (core)."
                _ = Fleet.Application.Sweep.Change.fitting([Compose.member("leaf"), Compose.member("app", depending: ["leaf"])], after: text, keeping: [])
            }
            let said = Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self)
            #expect(said.contains("resolved without app: "))
            #expect(said.contains("XML"))
        }

        @Test
        func `an address that names no repository on GitHub is no stranger`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write(
                """
                // swift-tools-version: 6.2
                import PackageDescription
                let package = Package(name: "a", dependencies: [.package(url: "https://example.com/codec", branch: "main"), .package(url: "https://github.com/rule-codes/gone", branch: "main")], targets: [])
                """,
                to: "a/Package.swift"
            )
            let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path("\(stage.root)/a")))
            #expect(member.addresses.count == 2)
            #expect(Fleet.Application.Sweep.Change.strangers(among: [member], at: [:], renamed: .init()) == ["rule-codes/gone"])
        }

        @Test
        func `an answer is given only for a commit that Git can name`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write(#"[{"name": "leaf", "sha": "a"}]"#, to: "heads.json")
            var command = Fleet.Application.Sweep.Change()
            command.repository = "leaf"
            command.before = "x"
            command.after = "y"
            command.work = stage.root
            #expect(throws: Fleet::Fleet.Error.configuration("\"x\" is no commit of leaf")) { try command.answers() }
        }

        @Test(.hang)
        func `packages that do not resolve, and ask nothing that can be left out, stop with the resolution's words`() async throws {
            let work = try Listings.folder()
            defer { Fleet.Application.Sweep.remove(work) }
            typealias Outside = Fleet.Application.Sweep.Outside.Test
            let origin = "\(work)/origin/rule-codes"
            let leaf = try await Outside.package("leaf", taking: [], in: origin)
            func asking(_ traits: Swift.String) async throws -> Swift.String {
                try await Outside.package("asking", taking: [".package(url: \"https://github.com/rule-codes/leaf\", branch: \"main\"\(traits))"], in: origin)
            }
            let before = try await asking(", traits: [\"XML\"]")
            let after = try await Listings.move("asking", in: work).description
            let app = try await Outside.package("app", taking: [".package(url: \"https://github.com/rule-codes/asking\", branch: \"main\")"], in: origin)
            try Fleet.Application.Compose.write(
                Fleet.Application.Sweep.Heads.text([("app", app), ("asking", after), ("leaf", leaf)].map { .init(name: $0.0, owner: "rule-codes", sha: $0.1) }),
                at: "\(work)/heads.json"
            )
            try Fleet.Application.Compose.write(#"[{"name": "app", "deps": ["asking"]}, {"name": "asking", "deps": ["leaf"]}, {"name": "leaf"}]"#, at: "\(work)/graph.json")
            var command = Fleet.Application.Sweep.Change()
            command.repository = "asking"
            command.before = before
            command.after = after
            command.work = work
            command.fleet = "\(work)/fleet"
            await #expect { try await command.lists(site: "\(work)/origin") } throws: { "\($0)".contains("the packages do not resolve together: ") }
        }

        @Test(.hang)
        func `a head that is no commit is refused by its name`() async throws {
            let work = try Listings.folder()
            defer { Fleet.Application.Sweep.remove(work) }
            let before = try await Listings.Form.package("leaf", taking: "", in: "\(work)/origin/rule-codes")
            let after = try await Listings.move("leaf", in: work).description
            try Fleet.Application.Compose.write(
                #"[{"name": "leaf", "sha": "\#(before)"}, {"name": "app", "sha": "x", "unreadable": true}]"#,
                at: "\(work)/heads.json"
            )
            try Fleet.Application.Compose.write(#"[{"name": "leaf"}, {"name": "app", "deps": ["leaf"]}]"#, at: "\(work)/graph.json")
            var command = Fleet.Application.Sweep.Change()
            command.repository = "leaf"
            command.before = before
            command.after = after
            command.work = work
            command.fleet = "\(work)/fleet"
            await #expect {
                try await command.lists(site: "\(work)/origin")
            } throws: {
                "\($0)".contains("\"x\" is no commit of app")
            }
        }
    }
#endif
