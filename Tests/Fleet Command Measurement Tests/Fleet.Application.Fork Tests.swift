#if Command
    import Fleet_Command_Test_Support
    import Command
    import Diagnostic
    import Environment
    import File_System
    import Git
    import JSON
    import Lint_Check
    import Fleet
    import Fleet_Policy
    import Fleet_Fork
    import Fleet_Source
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Fork Tests` {
        typealias Fork = Fleet.Application.Fork
        typealias Issue = Fleet.Application.Issue

        static let packages = Fleet.Inventory(rows: [
            .init(repository: .init(owner: "rule-codes", name: "box"), kind: "composition"),
            .init(repository: .init(owner: "rule-codes", name: "old"), archived: true),
            .init(repository: .init(owner: "rule-codes", name: "Issues"), kind: "control"),
            .init(repository: .init(owner: "rule-forks", name: "a-b"), kind: "fork"),
        ])

        static func standing(_ text: Swift.String) async -> [Fleet.Fork.Fallback.Standing] {
            let accepted = Fleet.Fork.Accepted(stated: ["fallback `Box.parse`: a text in UTF-16, \(text)"])
            let states: [Swift.String: Issue.State] = ["7": .open, "8": .closed]
            return await Fork.fallbacks(of: accepted, packages: Self.packages) { states[$0.number] ?? .unread }.map(\.standing)
        }

        @Test func `the default traits of a manifest that computes them are read from its dump`() {
            let dump = """
                {"name": "original", "traits": [
                  {"name": "Shrinking", "enabledTraits": []},
                  {"name": "default", "enabledTraits": ["Shrinking"]}
                ]}
                """
            #expect(Fleet.Application.Fork.defaults(dumped: dump) == ["Shrinking"])
            #expect(Fleet.Application.Fork.defaults(dumped: #"{"name": "original", "traits": [{"name": "Shrinking", "enabledTraits": []}]}"#) == nil)
            #expect(Fleet.Application.Fork.defaults(dumped: "error: no manifest") == nil)
        }

        @Test func `a fallback names an open issue of a package by its short form, its address or a link`() async {
            for text in [
                "rule-codes/box#7.", "https://github.com/rule-codes/box/issues/7", "[rule-codes/box#7](https://github.com/rule-codes/box/issues/7)",
                "rule-codes/box#8, now rule-codes/box#7",
            ] {
                #expect(await Self.standing(text) == [.open("rule-codes/box#7")])
            }
        }

        @Test func `a closed issue, one outside the packages of rule.codes and no issue are told apart, and an unread one is said to be so`() async {
            #expect(await Self.standing("rule-codes/box#8") == [.closed("rule-codes/box#8")])
            #expect(await Self.standing("https://github.com/rule-codes/box/issues/8") == [.closed("rule-codes/box#8")])
            #expect(await Self.standing("rule-codes/box#9") == [.unread("rule-codes/box#9")])
            for repository in ["rule-codes/Issues", "rule-codes/old", "rule-forks/a-b", "outside/box"] {
                #expect(await Self.standing("\(repository)#7") == [.foreign("\(repository)#7")])
            }
            #expect(await Self.standing("there is no issue yet") == [.unnamed])
        }

        @Test func `an issue's state is read from GitHub's answer, one that is not there is not open, and no answer is unread`() {
            #expect(Fleet.Application.Issue.state(answer: #"{"number":7,"state":"open"}"#, said: "") == .open)
            #expect(Fleet.Application.Issue.state(answer: #"{"number":7,"state":"closed"}"#, said: "") == .closed)
            #expect(Fleet.Application.Issue.state(answer: "no json", said: "") == .unread)
            #expect(Fleet.Application.Issue.state(answer: nil, said: "curl: (22) The requested URL returned error: 404") == .closed)
            #expect(Fleet.Application.Issue.state(answer: nil, said: "curl: (22) The requested URL returned error: 403") == .unread)
        }

        @Test func `each step of the fork command selects the command of its own name`() throws {
            for name in ["closure", "eval", "follow", "oracle", "input", "own", "surface", "grew", "upstreams", "issues", "baselines"] {
                let fork = try Command.parse(Fleet.Application.Fork.self, from: ["closure", "follow"].contains(name) ? [name, "a/m"] : [name], initial: .init(Fleet.Application.Fork.Oracle()))
                #expect(type(of: fork.step).configuration.name == name)
            }
        }

        @Test func `a package is one of rule-codes that is no control repository, is not archived and has a class`() {
            let packages = Fleet.Inventory(rows: [
                .init(repository: .init(owner: "Rule-Codes", name: "box"), kind: "atom"), .init(repository: .init(owner: "rule-codes", name: "none"), kind: "none"),
                .init(repository: .init(owner: "rule-codes", name: "unstated")),
            ])
            #expect(Fleet.Application.Fork.isPackage("rule-codes/box", in: packages))
            #expect(!Fleet.Application.Fork.isPackage("rule-codes/none", in: packages))
            #expect(Fleet.Application.Fork.isPackage("rule-codes/unstated", in: packages))
            #expect(!Fleet.Application.Fork.isPackage("rule-codes/gone", in: packages))
        }

        @Test func `an issue named twice is asked for once`() async {
            let accepted = Fleet.Fork.Accepted(stated: ["fallback `A.a`: rule-codes/box#7", "fallback `B.b`: rule-codes/box#7"])
            await confirmation(expectedCount: 1) { asked in
                let fallbacks = await Fork.fallbacks(of: accepted, packages: Self.packages) { _ in
                    asked()
                    return .open
                }
                #expect(fallbacks.map(\.standing) == [.open("rule-codes/box#7"), .open("rule-codes/box#7")])
                #expect(fallbacks.map(\.difference.subject) == ["A.a", "B.b"])
            }
        }

        @Test func `the default traits of a dump that enables none are none, and text after them that is no name is left out`() {
            #expect(Fleet.Application.Fork.defaults(dumped: #"{"traits": [{"name": "default", "enabledTraits": []}]}"#) == [])
            #expect(Fleet.Application.Fork.defaults(dumped: #"{"traits": [{"name": "default"}]}"#) == nil)
            #expect(Fleet.Application.Fork.defaults(dumped: "{}") == nil)
        }

        #if !os(Windows)
            static let sha = Swift.String(repeating: "a", count: 40)

            static func inventory(_ rows: Swift.String...) -> Swift.String { "{\"placement\": [\(rows.joined(separator: ", "))]}" }

            static func refusal(_ body: () async throws(Fleet.Error) -> Void) async -> Swift.String {
                do throws(Fleet.Error) {
                    try await body()
                    return ""
                } catch {
                    return "\(error)"
                }
            }

            @Test(.hang)
            func `a fork's checkout is found in the inventory by origin's address, with its commit`() async throws {
                let stage = try Fleet.Application.Stage()
                let head = try await stage.repository("fork", origin: "https://github.com/rule-forks/a-m")
                let inventory = "\(stage.root)/inventory.json"
                let row = #"{"repository": "rule-forks/a-m", "class": "fork", "upstream": "https://github.com/a/m", "matches": "1.0.0"}"#
                try stage.write(Self.inventory(row), to: "inventory.json")
                let found = try await Fork.subject(of: "\(stage.root)/fork", inventory: inventory)
                #expect(found.checkout == "\(stage.root)/fork")
                #expect(found.subject.repository.description == "rule-forks/a-m")
                #expect(found.subject.revision.description == head)
                #expect(found.subject.upstream == "https://github.com/a/m")
                #expect(found.subject.matches == "1.0.0")
                for (part, other) in [("rule-forks/a-m", "rule-forks/b"), ("\"fork\"", "\"atom\""), ("upstream", "u"), ("matches", "m")] {
                    try stage.write(Self.inventory(row.replacing(part, with: other)), to: "inventory.json")
                    let said = await Self.refusal { () async throws(Fleet.Error) in _ = try await Fork.subject(of: "\(stage.root)/fork", inventory: inventory) }
                    #expect(said.contains("states no fork rule-forks/a-m with an upstream and the version it matches"), "\(part)")
                }
            }

            @Test(.hang)
            func `a folder that is no checkout, or whose origin names no repository, is refused`() async throws {
                let stage = try Fleet.Application.Stage()
                _ = try await stage.repository("alone", origin: "nowhere")
                _ = try await stage.repository("bare")
                func said(_ folder: Swift.String) async -> Swift.String {
                    await Self.refusal { () async throws(Fleet.Error) in _ = try await Fork.subject(of: "\(stage.root)/\(folder)", inventory: "") }
                }
                #expect(await said("alone").contains("cannot tell the repository from origin's URL nowhere; expected …/owner/name"))
                #expect(await said("bare").contains("cannot read the Git checkout at \(stage.root)/bare: "))
                #expect(await said("gone").contains("cannot resolve \(stage.root)/gone: "))
            }

            @Test(.hang)
            func `a tool's folder for a repository is under the folder given, else under the temporary one`() async throws {
                let stage = try Fleet.Application.Stage()
                #expect(try Fork.work("\(stage.root)/given", tool: "own", for: "a/b") == "\(stage.root)/given/a-b")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try Environment.write("TMPDIR", to: "\(root)/")
                        #expect(try Fleet.Application.Fork.work("", tool: "own", for: "a/b") == "\(root)/rule-fork-own/a-b")
                        try Environment.write.unset("TMPDIR")
                        let name = Swift.String(root.dropFirst())
                        let folder = try Fleet.Application.Fork.work("", tool: "own", for: name)
                        #expect(folder.hasSuffix("/tmp/rule-fork-own/\(name.replacing("/", with: "-"))"))
                        Fleet.Application.Sweep.remove(folder)
                    }
                }
            }

            @Test(.hang)
            func `an upstream is cloned at the version's tag, with or without a v`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("one", to: "upstream/a.txt")
                _ = try await stage.repository("upstream", tags: ["1.0.0", "v2.0.0"])
                let (upstream, clone) = ("\(stage.root)/upstream", "\(stage.root)/clone")
                try stage.write("left", to: "clone/old.txt")
                for version in ["1.0.0", "2.0.0"] {
                    try Fork.clone(upstream, at: version, to: clone)
                    #expect(try stage.text("clone/a.txt") == "one")
                    #expect(try !stage.exists("clone/old.txt"))
                }
                let gone = await Self.refusal { () async throws(Fleet.Error) in try Fork.clone(upstream, at: "3.0.0", to: clone) }
                #expect(gone.contains("cannot clone \(upstream) at the tag 3.0.0 or v3.0.0: "))
                #expect(gone.contains("v3.0.0 not found"))
                let unnamed = await Self.refusal { () async throws(Fleet.Error) in try Fork.clone(upstream, at: "a..b", to: clone) }
                #expect(unnamed.contains("va..b is not a name Git takes for a tag"))
                #expect(try !stage.exists("clone"))
            }

            @Test(.hang)
            func `an upstream is fetched at one commit, and a commit that is none or is not there is refused`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("one", to: "upstream/a.txt")
                let head = try await stage.repository("upstream")
                let (upstream, copy) = ("file://\(stage.root)/upstream", "\(stage.root)/copy")
                try stage.write("left", to: "copy/old.txt")
                try Fork.fetch(upstream, commit: head, to: copy)
                #expect(try stage.text("copy/a.txt") == "one")
                #expect(try !stage.exists("copy/old.txt"))
                #expect(await Self.refusal { () async throws(Fleet.Error) in try Fork.fetch(upstream, commit: "main", to: copy) }.contains("main is not a commit Git names"))
                #expect(
                    await Self.refusal { () async throws(Fleet.Error) in try Fork.fetch(upstream, commit: Self.sha, to: copy) }
                        .contains("cannot fetch \(Self.sha) of \(upstream): ")
                )
            }

            @Test(.hang)
            func `the differences are the inventory's, never the README's, and without the inventory there are none`() async throws {
                let stage = try Fleet.Application.Stage()
                let stated = #"{"what": ["A.b"], "reason": "on purpose", "detail": "gone", "kind": "missing"}"#
                try stage.write(
                    Self.inventory(#"{"repository": "rule-forks/a-m", "class": "fork", "excludes": [\#(stated)]}"#, #"{"repository": "rule-forks/a-n", "class": "fork"}"#),
                    to: "inventory.json"
                )
                func accepted(_ name: Swift.String, _ inventory: Swift.String = "inventory.json") async throws(Fleet.Error) -> [Swift.String] {
                    try await Fork.accepted(of: .init(owner: "rule-forks", name: name), inventory: "\(stage.root)/\(inventory)")
                        .differences.map(\.text)
                }
                #expect(try await accepted("a-m") == ["missing `A.b`: gone"])
                #expect(try await accepted("a-n") == [])
                #expect(await !Self.refusal { () async throws(Fleet.Error) in _ = try await accepted("a-m", "gone.json") }.isEmpty)
            }

            @Test(.hang)
            func `the accepted differences are printed and written, and a fallback without an open issue fails`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(Self.inventory(#"{"repository": "rule-codes/box", "class": "atom"}"#), to: "inventory.json")
                try stage.tool("gh", "echo open")
                let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = stage.root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        typealias Fork = Fleet.Application.Fork
                        let subject = Fleet::Fleet.Fork.Oracle.Subject(
                            repository: .init(owner: "rule-forks", name: "a-m"),
                            revision: try Fleet.Application.Sweep.Head(sha: Swift.String(repeating: "a", count: 40)).commit(of: ""),
                            upstream: "a/m",
                            matches: "1.0.0"
                        )
                        let accepted = Fleet::Fleet.Fork.Accepted(stated: ["wrong `A`: x", "fallback `B.b`: outside/box#7", "fallback `C.c`: rule-codes/box#7"])
                        let stale = Fleet::Fleet.Fork.Difference(kind: .fallback, subject: "S", number: 9, text: "stale")
                        let lines = Fork.lines(accepted, stale: [stale], of: subject)
                        #expect(lines == ([stale] + accepted.faulty).map { $0.json(of: subject).serialize() + "\n" }.joined())
                        let unfinished = try await Fork.unfinished(accepted, of: subject, inventory: "\(root)/inventory.json", tool: "own")
                        #expect(unfinished.failed)
                        #expect(unfinished.lines.hasSuffix("\n"))
                        #expect(unfinished.lines.contains("outside/box#7"))
                        let finished = try await Fork.unfinished(.init(), of: subject, inventory: "\(root)/gone.json", tool: "own")
                        #expect(finished.lines.isEmpty && !finished.failed)
                        Fork.tell("Working copy of https://a/b resolved at main (1)\nBuilding\n")
                    }
                }
                let said = Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self).split(separator: "\n")
                #expect(said.count { $0.hasPrefix("difference ") } == 4)
                #expect(said.contains { $0.contains("not finished until rule-codes/box#7 is closed: ") })
                #expect(said.contains("rule codes fork own: rule-forks/a-m: not finished: it falls back to the upstream's engine in `B.b`, `C.c`"))
                #expect(said.last == "Working copy of https://a/b resolved at main (1)")
            }

            static let swift = """
                case "$*" in *dump-package*) [ -e "$ANSWERS/dump" ] && cat "$ANSWERS/dump" || exit 1;; esac
                """

            private static func upstream(
                _ manifest: Swift.String,
                tag: Swift.String = "1.0.0",
                faked: Swift.Bool = true
            ) async throws -> (stage: Fleet.Application.Stage, head: Swift.String) {
                let stage = try Fleet.Application.Stage()
                if faked { try stage.tool("swift", Self.swift) }
                if !manifest.isEmpty { try stage.write(manifest, to: "upstream/Package.swift") }
                try stage.write("public struct Kept {}\n", to: "upstream/Sources/M/M.swift")
                return (stage, try await stage.repository("upstream", tags: [tag]))
            }

            @Test(.hang)
            func `a fork's standing takes its upstream's default traits and its API at the baseline`() async throws {
                let manifest = """
                    // swift-tools-version: 6.2
                    import PackageDescription
                    let package = Package(name: "m", traits: [.default(enabledTraits: ["A"]), "A"], targets: [.target(name: "M")])
                    """
                let (stage, head) = try await Self.upstream(manifest, faked: false)
                try stage.write("## What is kept from it\n\n- `Sources/M`: the same\n", to: "fork/README.md")
                try stage.write("public struct Kept {}\n", to: "fork/Sources/M/M.swift")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String, head = head as Swift.String] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        let fork = Fleet::Fleet.Repository.Standing(kind: "fork")
                        let repository = Fleet::Fleet.Repository.Slug(owner: "rule-forks", name: "a-m")
                        let url = "file://\(root)/upstream"
                        let whole = Fleet.Application.Fork.standing(
                            fork,
                            of: .init(repository: repository, upstream: url, matches: "1.0.0", baseline: head),
                            at: "\(root)/fork"
                        )
                        #expect(whole.line == nil)
                        #expect(whole.standing.defaults == ["A"])
                        let expected = Fleet::Fleet.Source.Surface.upstream(
                            of: [(path: "Sources/M/M.swift", text: "public struct Kept {}\n")],
                            beside: ["Package.swift", "Sources/M/M.swift"],
                            in: ["Sources/M": "M"]
                        )
                        var surface = try #require(whole.standing.upstream)
                        #expect(surface.kept == ["Sources/M/M.swift"])
                        surface.kept = expected.kept
                        #expect(surface == expected)
                        for folder in ["upstream", "baseline"] {
                            #expect(try !File.System.Stat.exists(at: Fleet.Application.Compose.path("\(root)/rule-fork-\(folder)/rule-forks-a-m")))
                        }
                        let bare = Fleet.Application.Fork.standing(
                            fork,
                            of: .init(repository: repository, upstream: url, matches: "1.0.0", baseline: head),
                            at: "\(root)/gone"
                        )
                        #expect(bare.standing.upstream?.kept == [])
                        let atom = Fleet::Fleet.Repository.Standing(kind: "atom")
                        #expect(Fleet.Application.Fork.standing(atom, of: .init(repository: repository), at: root).standing == atom)
                        #expect(Fleet.Application.Fork.standing(fork, of: nil, at: root).line == nil)
                    }
                }
            }

            @Test(.hang)
            func `what the upstream declares in a target at a path of its own passes, and what the fork adds does not`() async throws {
                let manifest = """
                    // swift-tools-version: 6.2
                    import PackageDescription
                    let package = Package(name: "m", targets: [
                        .target(name: "Kit", path: "Kit/Code"),
                        .testTarget(name: "Kit Tests", dependencies: ["Kit"], path: "Kit/Checks"),
                    ])
                    """
                let original = "import Foundation\npublic struct Kit {\n    let serverPath: String\n}\n"
                let changed = "import Foundation\npublic struct Kit {\n    let serverPath: String\n    let added: String\n}\n"
                let stage = try Fleet.Application.Stage()
                for side in ["upstream", "fork"] {
                    try stage.write(manifest, to: "\(side)/Package.swift")
                    try stage.write("struct Checked {}\n", to: "\(side)/Kit/Checks/C.swift")
                }
                try stage.write(original, to: "upstream/Kit/Code/K.swift")
                try stage.write(changed, to: "fork/Kit/Code/K.swift")
                let head = try await stage.repository("upstream")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String, head = head as Swift.String, changed = changed as Swift.String] in
                    try Fleet.Application.Stage.enter(root)
                    let row = Fleet::Fleet.Inventory.Row(
                        repository: .init(owner: "rule-forks", name: "a-m"),
                        upstream: "file://\(root)/upstream",
                        baseline: head
                    )
                    let found = Fleet.Application.Fork.standing(.init(kind: "fork"), of: row, at: "\(root)/fork")
                    let surface = try #require(found.standing.upstream)
                    #expect(surface.folders == ["Kit/Code": "Kit"])
                    #expect(surface.imports == ["Kit": ["Foundation"]])
                    let page = Fleet::Fleet.Source.Surface.Page(path: "Kit/Code/K.swift", text: changed)
                    Fleet::Fleet.Policy.$current.withValue(.tested) {
                        #expect(page.passes(rule: "foundation import", line: 1, column: 1, in: surface))
                        #expect(page.passes(rule: "raw concept", line: 3, column: 9, in: surface))
                        #expect(!page.passes(rule: "raw concept", line: 4, column: 9, in: surface))
                    }
                    #expect(try Fleet.Application.Fork.Own.sources(of: "\(root)/fork").map(\.path) == ["Kit/Code/K.swift"])
                }
            }

            @Test(.hang)
            func `a fork's unchanged upstream tests give no real clock and no test run trait finding, and its own tests do`() async throws {
                let manifest = """
                    // swift-tools-version: 6.2
                    import PackageDescription
                    let package = Package(name: "m", targets: [
                        .target(name: "Kit", path: "Kit/Sources"),
                        .testTarget(name: "Kit Tests", dependencies: ["Kit"], path: "Kit/Tests"),
                    ])
                    """
                let stage = try Fleet.Application.Stage()
                for side in ["upstream", "fork"] {
                    try stage.write(manifest, to: "\(side)/Package.swift")
                    try stage.write("public struct Kit {}\n", to: "\(side)/Kit/Sources/K.swift")
                    try stage.write("struct Unchanged {}\n", to: "\(side)/Kit/Tests/Unchanged.swift")
                }
                try stage.write("struct Changed {}\n", to: "upstream/Kit/Tests/Changed.swift")
                try stage.write("struct Changed {} \n", to: "fork/Kit/Tests/Changed.swift")
                try stage.write("struct Added {}\n", to: "fork/Kit/Tests/Added.swift")
                let head = try await stage.repository("upstream")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String, head = head as Swift.String] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        let row = Fleet::Fleet.Inventory.Row(
                            repository: .init(owner: "rule-forks", name: "a-m"),
                            upstream: "file://\(root)/upstream",
                            baseline: head
                        )
                        let found = Fleet.Application.Fork.standing(.init(kind: "fork"), of: row, at: "\(root)/fork")
                        #expect(found.standing.upstream?.kept == ["Kit/Tests/Unchanged.swift"])

                        let files = ["Kit/Tests/Unchanged.swift", "Kit/Tests/Changed.swift", "Kit/Tests/Added.swift"]
                        let findings = ["real clock", "test run trait"].flatMap { rule in
                            files.map { file in
                                Lint.Check.Finding(
                                    rule: .init(engine: .init("swift-linter"), token: rule),
                                    diagnostic: .init(
                                        location: .init(fileID: file, filePath: "\(root)/fork/\(file)", line: 1, column: 1),
                                        severity: .warning,
                                        identifier: rule,
                                        message: rule
                                    ),
                                    repair: .unavailable(.init(code: "unavailable", detail: file))
                                )
                            }
                        }
                        let revision = Swift.String(repeating: "a", count: 40)
                        let measurement = Lint.Check.Measurement(
                            engine: .init("swift-linter"),
                            subject: .init(identity: "rule-forks/a-m@\(revision)", root: "\(root)/fork", artifacts: []),
                            rules: .init(active: [], applicable: []),
                            files: files.map { "\(root)/fork/\($0)" },
                            verdict: .findings(findings)
                        )
                        let application = Fleet::Fleet.Source.Application(standing: found.standing)
                        let passed = application.passing([measurement], root: "\(root)/fork/").flatMap(\.suppressions)
                        #expect(passed.map(\.rule.token) == ["real clock", "test run trait"])
                        #expect(passed.allSatisfy { $0.diagnostic.location.file.path?.string.hasSuffix("/Unchanged.swift") == true })
                    }
                }
            }

            @Test(.hang)
            func `what a fork's row or its upstream does not state is said, a line each`() async throws {
                let (stage, _) = try await Self.upstream("let package = Package(name: \"m\", traits: traits)")
                try stage.write(#"{"traits": [{"name": "default", "enabledTraits": ["B"]}]}"#, to: "answers/dump")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root, ["ANSWERS": "\(root)/answers"])
                        let fork = Fleet::Fleet.Repository.Standing(kind: "fork")
                        let url = "file://\(root)/upstream"
                        func standing(upstream: Swift.String?, matches: Swift.String?, baseline: Swift.String? = nil) -> (defaults: Swift.Set<Swift.String>?, lines: [Swift.Substring]) {
                            let row = Fleet::Fleet.Inventory.Row(repository: .init(owner: "rule-forks", name: "a-m"), upstream: upstream, matches: matches, baseline: baseline)
                            let found = Fleet.Application.Fork.standing(fork, of: row, at: root)
                            return (found.standing.defaults, (found.line ?? "").split(separator: "\n"))
                        }
                        let unstated = "rule codes lint: cannot read an upstream's default traits: rule.codes' inventory states no upstream and matched version for rule-forks/a-m"
                        let unmeasured = "rule codes lint: rule.codes' inventory states no baseline of \(url), so findings on its API count"
                        #expect(standing(upstream: nil, matches: "1.0.0").lines == [Swift.Substring(unstated)])
                        #expect(standing(upstream: url, matches: nil).lines == [Swift.Substring(unstated), Swift.Substring(unmeasured)])
                        let computed = standing(upstream: url, matches: "1.0.0")
                        #expect(computed.defaults == ["B"])
                        #expect(computed.lines == [Swift.Substring(unmeasured)])
                        let gone = standing(upstream: url, matches: "9.0.0", baseline: "main").lines
                        #expect(gone.first?.hasPrefix("rule codes lint: cannot read the default traits of \(url) 9.0.0: ") == true)
                        #expect(gone.last?.hasPrefix("rule codes lint: cannot read \(url) at main, so findings on its API count: ") == true)
                        Fleet.Application.Sweep.remove("\(root)/answers/dump")
                        #expect(standing(upstream: url, matches: "1.0.0").lines.first == "rule codes lint: \(url) 1.0.0 states no one list of default traits")
                    }
                }
            }

            @Test(.hang)
            func `an upstream without a manifest is said to have none`() async throws {
                let (stage, _) = try await Self.upstream("")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        let row = Fleet::Fleet.Inventory.Row(repository: .init(owner: "rule-forks", name: "a-m"), upstream: "file://\(root)/upstream", matches: "1.0.0")
                        let found = Fleet.Application.Fork.standing(.init(kind: "fork"), of: row, at: root)
                        #expect(found.line?.hasPrefix("rule codes lint: file://\(root)/upstream 1.0.0 has no readable Package.swift\n") == true)
                    }
                }
            }

            @Test(.hang)
            func `the surface of an upstream without a manifest names its targets by the usual folders`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("import Foundation\npublic struct Kit {}\n", to: "upstream/Sources/Kit/Kit.swift")
                let head = try await stage.repository("upstream")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String, head = head as Swift.String] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        let row = Fleet::Fleet.Inventory.Row(repository: .init(owner: "rule-forks", name: "a-m"), upstream: "file://\(root)/upstream", baseline: head)
                        let found = Fleet.Application.Fork.standing(.init(kind: "fork"), of: row, at: "\(root)/upstream")
                        let surface = try #require(found.standing.upstream)
                        #expect(surface.folders == [:])
                        #expect(surface.imports == ["Kit": ["Foundation"]])
                    }
                }
            }

            @Test(.hang)
            func `an upstream declares traits when a manifest names them and its dump holds one`() async throws {
                let (stage, _) = try await Self.upstream("let package = Package(name: \"m\")")
                try stage.write("noise\n{\"traits\": [{\"name\": \"A\", \"enabledTraits\": []}]}", to: "answers/dump")
                try stage.write("let traits = 1", to: "other/Package@swift-6.4.swift")
                try stage.write("traits", to: "text/Package.md")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root, ["ANSWERS": "\(root)/answers"])
                        typealias Fork = Fleet.Application.Fork
                        #expect(try await !Fork.declares("\(root)/upstream"))
                        #expect(try await !Fork.declares("\(root)/text"))
                        #expect(try await Fork.declares("\(root)/other"))
                        try Fleet.Application.Compose.write("{\"traits\": []}", at: "\(root)/answers/dump")
                        #expect(try await !Fork.declares("\(root)/other"))
                        try Fleet.Application.Compose.write("no object", at: "\(root)/answers/dump")
                        let torn = await #expect(throws: Fleet.Error.self) { try await Fork.dumped("\(root)/other") }
                        #expect(torn.map { "\($0)".contains("swift package dump-package in \(root)/other wrote no JSON: ") } == true)
                        Fleet.Application.Sweep.remove("\(root)/answers/dump")
                        let failed = await #expect(throws: Fleet.Error.self) { try await Fork.dumped("\(root)/other") }
                        #expect(failed.map { "\($0)".contains("swift package dump-package in \(root)/other exited with 1") } == true)
                    }
                }
            }

            @Test(.hang)
            func `without swift no default traits are read`() async throws {
                let (stage, _) = try await Self.upstream("let package = Package(name: \"m\", traits: traits)")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        let row = Fleet::Fleet.Inventory.Row(repository: .init(owner: "rule-forks", name: "a-m"), upstream: "file://\(root)/upstream", matches: "1.0.0")
                        #expect(Fleet.Application.Fork.standing(.init(kind: "fork"), of: row, at: root).standing.defaults == nil)
                    }
                }
            }
        #endif
    }
#endif
