#if Command && !os(Windows)
    import File_System
    import Git
    import JSON
    import Rule
    import Rule_Composition
    import Rule_Readme
    import Rule_Sweep
    import Sweep
    import Testing
    import Version

    @testable import Rule_Command

    @Suite struct `Rule.Application.Sweep.Form Tests` {
        @Test
        func `the key of a live result is the key of the same package from a frozen list that holds it and what is beneath it`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-form-tests", key: "", suffix: "")
            let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-form-"))"
            defer { Rule.Application.Sweep.remove(work) }
            var live: [Swift.String: Rule.Application.Sweep.Head] = [:]
            for (name, dependency) in [("app", "core"), ("core", "leaf"), ("leaf", ""), ("unrelated", "")] {
                live[name] = .init(sha: try await Self.package(name, taking: dependency, in: "\(work)/live"))
            }
            let frozen = live.filter { $0.key != "unrelated" }
            for (name, head) in frozen {
                try await Rule.Application.Sweep.fetch(name, at: .init(sha: head.sha, owner: "live"), into: "\(work)/frozen", site: work)
            }

            let first = try await Self.measurement(of: "app", in: "\(work)/live", at: live)
            let second = try await Self.measurement(of: "app", in: "\(work)/frozen", at: frozen)

            #expect(first.content == second.content)
            #expect(first.beneath == second.beneath)
            let tree = try await Self.run(["git", "rev-parse", "HEAD^{tree}"], in: "\(work)/live/app")
            #expect(first.content.hasPrefix("\(tree):"))
            #expect(first.beneath.keys.sorted() == ["core", "leaf"])
        }

        @Test
        func `the release form is the same when it is derived twice`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-form-tests", key: "", suffix: "")
            let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-form-"))"
            defer { Rule.Application.Sweep.remove(work) }
            let sha = try await Self.package("app", taking: "core", in: "\(work)/live")
            var trees: [Swift.String] = []
            for folder in ["first", "second"] {
                try await Rule.Application.Sweep.fetch("app", at: .init(sha: sha, owner: "live"), into: "\(work)/\(folder)", site: work)
                let root = "\(work)/\(folder)/app"
                let commit = try Rule.Application.Sweep.Form.apply(to: root)
                #expect(try Rule.Application.Sweep.Form.apply(to: root) == commit)
                for reference in ["refs/heads/main", "refs/tags/0.1.0"] {
                    #expect(try await Self.run(["git", "rev-parse", reference], in: root) == commit.description)
                }
                trees.append(try await Self.run(["git", "rev-parse", "HEAD^{tree}"], in: root))
                let manifest = try Rule::Rule.Composition.text(at: File.Path("\(root)/Package.swift"))
                #expect(manifest.contains(".upToNextMinor(from: \"0.1.0\")"))
                #expect(!manifest.contains("branch:"))
            }
            #expect(trees.first == trees.last)
        }

        @Test
        func `SwiftPM resolves the release form of a package from mirrors in the release form`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-form-tests", key: "", suffix: "")
            let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-form-"))"
            defer { Rule.Application.Sweep.remove(work) }
            var heads: [Swift.String: Rule.Application.Sweep.Head] = [:]
            for (name, dependency) in [("app", "core"), ("core", "leaf"), ("leaf", "")] {
                heads[name] = .init(sha: try await Self.package(name, taking: dependency, in: "\(work)/origin/rule-codes"))
            }
            try await Rule.Application.Sweep.fetch("app", at: .init(sha: heads["app"]?.sha ?? ""), into: "\(work)/root", site: "\(work)/origin")
            let root = "\(work)/root/app"
            let pinned = Rule.Application.Sweep.Pinned(
                heads: heads,
                graph: [
                    "core": .init(name: "core", kind: nil, files: 0, dependencies: ["leaf"])
                ],
                directory: "\(work)/pinned"
            )

            try await pinned.pin(root, to: ["core"], site: "\(work)/origin")
            try Rule.Application.Sweep.Form.apply(to: root)
            _ = try await Self.run(["swift", "package", "resolve"], in: root)

            let resolved = try Rule::Rule.Composition.text(at: File.Path("\(root)/Package.resolved"))
            #expect(resolved.contains("\"0.1.0\""))
            #expect(try Rule.Application.Sweep.Pinned.mismatch(in: "\(root)/.build/checkouts", at: heads, mirrors: pinned.directory) == nil)
        }

        @Test(.timeLimit(.minutes(5)))
        func `a package that takes a dependency by its former name builds with the renamed one at the sweep's head`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-form-tests", key: "", suffix: "")
            let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-form-"))"
            defer { Rule.Application.Sweep.remove(work) }
            var heads: [Swift.String: Rule.Application.Sweep.Head] = [:]
            for (name, dependency) in [("app", "core"), ("core", "leaf"), ("leaf", "")] {
                heads[name] = .init(sha: try await Self.package(name, taking: dependency, in: "\(work)/origin/rule-codes"))
            }
            let origin = "\(work)/origin/rule-codes/app"
            let manifest = try Rule::Rule.Composition.text(at: File.Path("\(origin)/Package.swift"))
            let former = manifest.replacing("rule-codes/core\"", with: "rule-codes/old-core\"").replacing("package: \"core\"", with: "package: \"old-core\"")
            try Rule.Application.Compose.write(former, at: "\(origin)/Package.swift")
            heads["app"] = .init(sha: try await `Rule.Application.Sweep.Pinned Tests`.commit(in: origin))
            try await Rule.Application.Sweep.fetch("app", at: .init(sha: heads["app"]?.sha ?? ""), into: "\(work)/root", site: "\(work)/origin")

            let unnamed = try await Rule.Application.Sweep.Graph.nodes(fleet: "\(work)/origin/rule-codes", heads: heads, inventory: .init(rows: []))
            let strangers = Rule.Application.Sweep.Fetch.strangers(among: unnamed, at: heads)
            #expect(strangers == ["rule-codes/old-core": ["app"]])
            let present = await Rule.Application.Sweep.Fetch.present(of: strangers.keys.sorted(), at: heads) { _ in .address("https://github.com/rule-codes/core") }.present
            let stated = Rule.Application.Sweep.Heads.text(heads.map { .init(name: $0.key, owner: $0.value.owner, sha: $0.value.sha) })
            try Rule.Application.Compose.write(Rule.Application.Sweep.Fetch.naming(try JSON.parse(stated), former: present).serialize(), at: "\(work)/heads.json")
            let named = try Rule.Application.Sweep.heads("\(work)/heads.json")
            #expect(named["core"]?.former == ["rule-codes/old-core"])

            let nodes = try await Rule.Application.Sweep.Graph.nodes(fleet: "\(work)/origin/rule-codes", heads: named, inventory: .init(rows: []))
            #expect(Rule.Application.Sweep.Fetch.strangers(among: nodes, at: named).isEmpty)
            let root = "\(work)/root/app"
            let pinned = Rule.Application.Sweep.Pinned(
                heads: named,
                graph: Dictionary(nodes.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first }),
                directory: "\(work)/pinned"
            )
            try await pinned.pin(root, to: ["app"], site: "\(work)/origin")
            try Rule.Application.Sweep.Form.apply(to: root, renames: pinned.renames)
            _ = try await Self.run(["swift", "build"], in: root)

            #expect(File.System.Stat.exists(at: File.Path("\(root)/.build/checkouts/core")))
            #expect(try Rule.Application.Sweep.Pinned.mismatch(in: "\(root)/.build/checkouts", at: named, mirrors: pinned.directory) == nil)
        }

        @Test
        func `a repository that is not the one the heads hold gets no former name`() async throws {
            let heads: [Swift.String: Rule.Application.Sweep.Head] = ["core": .init(sha: "1")]
            let answers: [Swift.String: Rule.Application.Sweep.Fetch.Answer] = [
                "rule-codes/a": .address("https://github.com/rule-codes/a"), "rule-codes/b": .address("https://github.com/rule-codes/gone"),
                "rule-codes/c": .address("https://github.com/rule-works/core"), "rule-codes/e": .refused,
            ]
            let asked = await Rule.Application.Sweep.Fetch.present(of: ["rule-codes/a", "rule-codes/b", "rule-codes/c", "rule-codes/d", "rule-codes/e"], at: heads) {
                answers[$0] ?? .lost
            }
            #expect(asked.present.isEmpty)
            #expect(asked.refused == ["rule-codes/e"])
        }

        @Test
        func `each package that takes a repository GitHub does not show, itself or beneath it, is marked in the heads`() throws {
            let nodes: [Rule.Composition.Plan.Node] = [
                .init(name: "app", kind: nil, files: 1, dependencies: ["core"]),
                .init(name: "core", kind: nil, files: 1, dependencies: [], outside: ["rule-codes/hidden"]),
                .init(name: "leaf", kind: nil, files: 1, dependencies: [], outside: ["apple/swift-log"]),
            ]
            let heads: [Swift.String: Rule.Application.Sweep.Head] = ["app": .init(sha: "1"), "core": .init(sha: "2"), "leaf": .init(sha: "3")]
            let strangers = Rule.Application.Sweep.Fetch.strangers(among: nodes, at: heads)
            #expect(strangers == ["rule-codes/hidden": ["core"]])
            #expect(Rule.Application.Sweep.Fetch.takers(of: [], in: strangers, among: nodes).isEmpty)
            let takers = Rule.Application.Sweep.Fetch.takers(of: ["rule-codes/hidden"], in: strangers, among: nodes)
            #expect(takers == ["app", "core"])

            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-form-tests", key: "", suffix: "")
            let file = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-form-"))"
            defer { Rule.Application.Sweep.remove(file) }
            let stated = Rule.Application.Sweep.Heads.text(heads.map { .init(name: $0.key, owner: $0.value.owner, sha: $0.value.sha) })
            try Rule.Application.Compose.write(Rule.Application.Sweep.Fetch.marking(try JSON.parse(stated), unreadable: takers).serialize(), at: file)
            #expect(try Rule.Application.Sweep.heads(file).filter(\.value.isUnreadable).keys.sorted() == ["app", "core"])
        }

        static func stage() async throws -> (stage: Rule.Application.Stage, root: Swift.String, sha: Git.Object.ID) {
            let stage = try Rule.Application.Stage()
            let sha = try await Self.package("app", taking: "core", in: stage.root)
            return (stage, "\(stage.root)/app", try #require(Git.Object.ID(rawValue: sha)))
        }

        static func refusal(_ body: () throws(Rule.Error) -> Void) -> Swift.String {
            do throws(Rule.Error) {
                try body()
                return ""
            } catch {
                return "\(error)"
            }
        }

        @Test(.timeLimit(.minutes(5)), arguments: ["rule-codes", "rule-works"])
        func `the install lines of a README name the release, whichever organization holds the package`(owner: Swift.String) async throws {
            let (stage, root, _) = try await Self.stage()
            let manifest = Rule::Rule.Readme.Manifest(try stage.text("app/Package.swift"))
            func readme(_ version: Version.Semantic?) -> Swift.String {
                let lines = Rule::Rule.Readme.install(repository: .init(owner: owner, name: "app"), package: "app", manifest: manifest, released: version)
                return "# app\n\n\(Rule::Rule.Readme.Section.install.rawValue)\n\n\(lines.map { "- \($0)" }.joined(separator: "\n"))\n"
            }
            try stage.write(readme(nil), to: "app/README.md")
            _ = try await `Rule.Application.Sweep.Pinned Tests`.commit(in: root)
            for setting in [["commit.gpgsign", "true"], ["gpg.format", "openpgp"], ["gpg.openpgp.program", "false"]] { _ = try await Self.run(["git", "config"] + setting, in: root) }
            try Rule.Application.Sweep.Form.apply(to: root)
            #expect(try await Self.run(["git", "log", "-1", "--format=%an|%ae"], in: root) == "rule|rule@rule.codes")
            #expect(try stage.text("app/README.md") == readme(.init(major: 0, minor: 1, patch: 0)))
            #expect(try await Self.run(["git", "status", "--porcelain"], in: root).isEmpty)
            let released = try await Self.run(["git", "rev-parse", "HEAD"], in: root)
            #expect(try Rule.Application.Sweep.Form.apply(to: root).description == released)
        }

        @Test(.timeLimit(.minutes(5)))
        func `a README without install lines stays as it is, and a package goes back to a commit with its branch`() async throws {
            let (stage, root, sha) = try await Self.stage()
            try stage.write("# app\n", to: "app/README.md")
            let head = try #require(Git.Object.ID(rawValue: try await `Rule.Application.Sweep.Pinned Tests`.commit(in: root)))
            #expect(try Rule.Application.Sweep.Form.apply(to: root) != head)
            #expect(try stage.text("app/README.md") == "# app\n")
            try Rule.Application.Sweep.Form.restore(root, to: sha)
            #expect(try !stage.exists("app/README.md"))
            #expect(try stage.text("app/Package.swift").contains("branch: \"main\""))
            for reference in ["HEAD", "refs/heads/main"] { #expect(try await Self.run(["git", "rev-parse", reference], in: root) == sha.description) }
        }

        @Test(.timeLimit(.minutes(5)))
        func `a package that names nothing of the fleet is its own release form`() async throws {
            let stage = try Rule.Application.Stage()
            _ = try await Self.package("leaf", taking: "", in: stage.root)
            try stage.write("# leaf\n", to: "leaf/README.md")
            let head = try await `Rule.Application.Sweep.Pinned Tests`.commit(in: "\(stage.root)/leaf")
            #expect(try Rule.Application.Sweep.Form.apply(to: "\(stage.root)/leaf").description == head)
        }

        @Test
        func `a former name is written anew in each manifest, that of the tests included`() throws {
            let stage = try Rule.Application.Stage()
            let taken = ".package(url: \"https://github.com/rule-codes/old\", branch: \"main\")"
            for file in ["Package.swift", "Package@swift-6.0.swift", "Tests/Package.swift", "Other.swift"] { try stage.write(taken, to: file) }
            #expect(try Rule.Application.Sweep.Form.manifests(in: stage.root) == ["Package.swift", "Package@swift-6.0.swift", "Tests/Package.swift"])
            let renames = Rule.Application.Sweep.renames(in: ["core": .init(sha: "1", former: ["rule-codes/old"])])
            try Rule.Application.Sweep.Form.rename(in: stage.root, by: renames)
            #expect(try stage.text("Tests/Package.swift") == taken.replacing("old", with: "core"))
            #expect(try stage.text("Package.swift") == taken.replacing("old", with: "core"))
            #expect(try stage.text("Other.swift") == taken)
        }

        @Test(.timeLimit(.minutes(5)))
        func `the content of a commit counts only the manifests it holds`() async throws {
            let (stage, root, sha) = try await Self.stage()
            let content = try Rule.Application.Sweep.Form.content(of: sha, in: root)
            try stage.write("let package = 1", to: "app/Package@swift-6.0.swift")
            #expect(try Rule.Application.Sweep.Form.content(of: sha, in: root) == content)
        }

        @Test(.timeLimit(.minutes(5)))
        func `a folder without a commit has no release form, and says so`() async throws {
            let (stage, root, sha) = try await Self.stage()
            try stage.write("let package = 1", to: "bare/Package.swift")
            let bare = "\(stage.root)/bare"
            let lost = try #require(Git.Object.ID(rawValue: Swift.String(repeating: "0", count: 40)))
            #expect(Self.refusal { () throws(Rule.Error) in _ = try Rule.Application.Sweep.Form.content(of: lost, in: root) }.hasPrefix("cannot read the content of \(root) at \(lost): "))
            #expect(Self.refusal { () throws(Rule.Error) in try Rule.Application.Sweep.Form.apply(to: bare) }.hasPrefix("cannot derive the release form of \(bare): "))
            #expect(Self.refusal { () throws(Rule.Error) in try Rule.Application.Sweep.Form.restore(bare, to: sha) }.hasPrefix("cannot put \(bare) back at \(sha): "))
            let missing = Self.refusal { () throws(Rule.Error) in try Rule.Application.Sweep.Form.release(root) { _ throws(Sweep::Sweep.Release.Error) in throw .missing("o/n") } }
            #expect(missing == "\(root) has no release form: o/n has no version: it is not in the release and was never released")
        }
    }

    extension `Rule.Application.Sweep.Form Tests` {
        static func package(_ name: Swift.String, taking dependency: Swift.String, in directory: Swift.String) async throws -> Swift.String {
            let root = "\(directory)/\(name)"
            let module = "\(name)_module"
            let taken = dependency.isEmpty ? "" : ".package(url: \"https://github.com/rule-codes/\(dependency)\", branch: \"main\")"
            let product = dependency.isEmpty ? "" : ".product(name: \"\(dependency)_module\", package: \"\(dependency)\")"
            try Rule.Application.Compose.make("\(root)/Sources/\(module)")
            try Rule.Application.Compose.write(
                """
                // swift-tools-version: 6.4
                import PackageDescription

                let package = Package(
                    name: "\(name)",
                    products: [.library(name: "\(module)", targets: ["\(module)"])],
                    dependencies: [\(taken)],
                    targets: [.target(name: "\(module)", dependencies: [\(product)])]
                )

                """,
                at: "\(root)/Package.swift"
            )
            try Rule.Application.Compose.write("public let \(name) = 1\n", at: "\(root)/Sources/\(module)/\(module).swift")
            _ = try await Self.run(["git", "init", "--quiet", "--initial-branch", "main"], in: root)
            return try await `Rule.Application.Sweep.Pinned Tests`.commit(in: root)
        }

        static func run(_ command: [Swift.String], in directory: Swift.String) async throws -> Swift.String {
            try await `Rule.Application.Sweep.Pinned Tests`.run(command, in: directory)
        }

        static func measurement(
            of name: Swift.String,
            in fleet: Swift.String,
            at heads: [Swift.String: Rule.Application.Sweep.Head]
        ) async throws -> (content: Swift.String, beneath: [Swift.String: Swift.String]) {
            let nodes = try await Rule.Application.Sweep.Graph.nodes(fleet: fleet, heads: heads, inventory: .init(rows: []))
            let graph = Dictionary(nodes.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            let subject = try #require(Rule::Rule.Sweep.Subject(name, in: graph))
            return (subject.content, subject.beneath)
        }
    }
#endif
