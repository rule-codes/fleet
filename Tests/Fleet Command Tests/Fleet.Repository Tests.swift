#if Command
    import File_System
    import Git
    import Git_Client
    import Lint
    import Lint_Place
    import Lint_Rule
    import Linter_Rule_Rules
    import Process
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Repository {
        @Suite struct Test {
            static let moved = Fleet.Inventory(rows: [
                .init(repository: .init(owner: "rule-works", name: "coordination"), kind: "product"),
                .init(repository: .init(owner: "rule-codes", name: "rule"), kind: "composition"),
            ])

            static let manifest =
                "let package = Package(name: \"coordination\", dependencies: ["
                + ".package(url: \"https://github.com/rule-interfaces/sync\", branch: \"main\")])"

            static func foreign(_ repository: Fleet.Repository.Slug, _ standing: Fleet.Repository.Standing) -> Swift.Int? {
                let coordinate = Fleet.Repository.Coordinate(repository, kind: Fleet.Kind(name: standing.kind))
                let rule = Lint.Rule.Bundle.rule.located(in: coordinate, standing: standing)
                    .first { $0.rule.id.underlying == "foreign package" }?.rule
                return rule?.observe(Lint.Source.parsed(from: Self.manifest, file: "Package.swift"), .error).findings.count
            }

            @Test func `a checkout whose origin names the old owner lints under the owner the inventory holds`() throws {
                let origin = try Fleet.Repository.origin("https://github.com/rule-codes/coordination.git")
                let (repository, line) = try Fleet.Repository.present(origin, in: Self.moved)
                #expect(repository == .init(owner: "rule-works", name: "coordination"))
                #expect(line?.contains("under rule-works, so it lints as rule-works/coordination") == true)
                let (standing, _) = Fleet.Application.Lint.standing(of: "\(repository)", in: Self.moved, stated: "")
                #expect(standing.kind == "product")
                #expect(Self.foreign(repository, standing) == 0)
                let (old, _) = Fleet.Application.Lint.standing(of: "\(origin)", in: Self.moved, stated: "")
                #expect(Self.foreign(origin, old) == 1)
            }

            @Test func `a repository the inventory holds under its origin's owner lints as it is, with no line`() throws {
                let (repository, line) = try Fleet.Repository.present(.init(owner: "rule-codes", name: "rule"), in: Self.moved)
                #expect(repository == .init(owner: "rule-codes", name: "rule"))
                #expect(line == nil)
                let (unknown, none) = try Fleet.Repository.present(.init(owner: "coenttb", name: "acme"), in: Self.moved)
                #expect(unknown == .init(owner: "coenttb", name: "acme"))
                #expect(none == nil)
            }

            @Test(arguments: ["apple-swift-nio", "swift-nio"])
            func `a checkout of an original is never taken for the fork of it, which may have the same name`(name: Swift.String) throws {
                let fork = Fleet.Repository.Slug(owner: "rule-forks", name: name)
                let inventory = Fleet.Inventory(rows: [.init(repository: fork, kind: "fork", upstream: "https://github.com/apple/swift-nio")])
                let original = Fleet.Repository.Slug(owner: "apple", name: "swift-nio")
                #expect(try Fleet.Repository.present(original, in: inventory).repository == original)
                #expect(try Fleet.Repository.present(fork, in: inventory).repository == fork)
                #expect(try Fleet.Repository.present(.init(owner: "coenttb", name: name), in: inventory).repository == fork)
            }

            @Test func `a name the inventory holds under two owners is an error that names both`() {
                let twice = Fleet.Inventory(rows: [
                    .init(repository: .init(owner: "rule-works", name: "census"), kind: "product"),
                    .init(repository: .init(owner: "rule-codes", name: "census"), kind: "product"),
                ])
                #expect {
                    _ = try Fleet.Repository.present(.init(owner: "coenttb", name: "census"), in: twice)
                } throws: { error in
                    "\(error)".contains("rule-codes/census, rule-works/census")
                }
            }

            @Test func `a checkout with an insteadOf rewrite lints under its real owner`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-repository-tests", key: "", suffix: "")
                let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-repository-tests-"))
                defer { try? root.delete.recursive() }
                let checkout = File.Path("\(root.path)/checkout")
                let git = Git.Client()
                try git.initialize(at: checkout, worktree: .created)
                try Self.run(["remote", "add", "origin", "https://github.com/rule-codes/rule"], at: checkout)
                try Self.run(["config", "url.\(root.path)/mirrors/.insteadOf", "https://github.com/rule-codes/"], at: checkout)
                let remote = try git.remote("origin", at: checkout)
                #expect(remote == "\(root.path)/mirrors/rule")
                let origin = try Fleet.Repository.origin(remote)
                #expect(origin == .init(owner: "mirrors", name: "rule"))
                let (repository, line) = try Fleet.Repository.present(origin, in: Self.moved)
                #expect(repository == .init(owner: "rule-codes", name: "rule"))
                #expect(line != nil)
            }

            @Test func `a remote that names no owner is an error that shows it`() {
                let error = #expect(throws: Fleet.Error.self) { try Fleet.Repository.origin("nowhere") }
                #expect(error.map { "\($0)".contains("cannot tell the repository from origin's URL nowhere") } == true)
            }

            #if !os(Windows)
                @Test(.hang) func `a checkout is a fork's where its origin is in rule-forks`() async throws {
                    let stage = try Fleet.Application.Stage()
                    for (folder, origin) in [("fork", "https://github.com/\(Fleet.forks)/swift-nio"), ("own", "https://github.com/rule-codes/rule"), ("alone", "")] {
                        _ = try await stage.repository(folder, origin: origin)
                    }
                    #expect(Fleet.Repository.forked(at: "\(stage.root)/fork"))
                    #expect(!Fleet.Repository.forked(at: "\(stage.root)/own"))
                    #expect(!Fleet.Repository.forked(at: "\(stage.root)/alone"))
                }
            #endif

            static func run(_ arguments: [Swift.String], at directory: File.Path) throws {
                let output = try Process.Spawn.run(
                    .init(
                        executable: Git.Client.installed,
                        arguments: ["-C", "\(directory)"] + arguments,
                        stdout: .pipe,
                        stderr: .pipe
                    )
                )
                guard case .exited(0) = output.status else {
                    throw Fleet.Error.repository(Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self))
                }
            }
        }
    }
#endif
