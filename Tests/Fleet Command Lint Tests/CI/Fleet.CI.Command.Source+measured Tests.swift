#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Byte
    import Environment
    import File_System
    import Fleet
    import Fleet_Composition
    import Fleet_Policy
    import Fleet_Source_Policy
    import Fleet_Source_Profile
    import JSON
    import NIST_FIPS_180
    import Lint_Check_Repair
    import Lint_Check_Report
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command
    @testable import Fleet_Source

    @Suite(.tested, .hang) struct `Fleet.CI.Command.Source+measured Tests` {
        typealias Stage = Fleet.Application.Stage

        static let lens = "origin/rule-codes/lens.git"

        static func stage(swiftlint: Swift.String = "echo '[]'") async throws -> Stage {
            let stage = try Stage()
            for (name, body) in [("swift-format", "exit 0"), ("swiftlint", swiftlint), ("linter", "exit 0")] {
                try await stage.program("#!/bin/sh\n\(body)\n", at: "tools/\(name)")
            }
            let policy = Fleet.Source.Policy.current
            for document in [policy.format.document, policy.format.repair, policy.lint.document] { try stage.write(document.contents, to: "tools/\(document.path)") }
            for bundle in policy.bundles {
                let document = policy.linter(bundle: bundle, rules: bundle.rules)
                try stage.write(document.contents, to: "tools/\(bundle.token)-\(document.path)")
            }
            try stage.write("// swift-tools-version: 6.4\n", to: "\(Self.lens)/Package.swift")
            try stage.write("public enum Lens {}\n", to: "\(Self.lens)/Sources/Lens/Lens.swift")
            try stage.write(".build/\n", to: "\(Self.lens)/.gitignore")
            _ = try await stage.repository("\(Self.lens)")
            try stage.write(#"{"placement": [{"repository": "rule-codes/lens", "class": "atom", "visibility": "public"}]}"#, to: "inventory.json")
            try stage.write(#"{"roles": []}"#, to: "roles.json")
            return stage
        }

        static func preparing(in root: Swift.String) throws -> Fleet.Application.Lint.Setting.Preparing {
            let folder = "\(root)/tools"
            func tool(_ name: Swift.String) throws -> Fleet.Source.Preparation.Tool {
                let text = try Fleet.Composition.text(at: Fleet.Application.Compose.path("\(folder)/\(name)"))
                return .init(origin: .local, digest: .init(NIST.FIPS.`180`.SHA256.digest([Byte](bitPatterns: text.utf8)).hex))
            }
            let (format, lint, linter) = (try tool("swift-format"), try tool("swiftlint"), try tool("linter"))
            let policy = Fleet.Source.Policy.current
            return { application in
                { subject, _, _, _, _ throws(Fleet.Error) in
                    func place(_ name: Swift.String) throws(Fleet.Error) -> File.Path { try Fleet.Application.Compose.path("\(folder)/\(name)") }
                    var profiles: [Swift.String: Lint.Check.Profile.Digest] = [:]
                    for bundle in policy.bundles {
                        let profile = policy.profile(
                            format: (executable: "\(folder)/swift-format", tool: format.digest, configuration: try place("\(policy.format.document.path)")),
                            lint: (executable: "\(folder)/swiftlint", tool: lint.digest, configuration: try place("\(policy.lint.document.path)")),
                            linter: (
                                executable: "\(folder)/linter", tool: linter.digest,
                                configuration: try place("\(bundle.token)-\(policy.linter(bundle: bundle, rules: bundle.rules).path)")
                            ),
                            bundle: bundle,
                            linterRules: bundle.rules,
                            repository: subject.repository.flatMap { Fleet.Repository.Coordinate($0, in: "rule-codes") },
                            linterEnvironment: application.linterEnvironment(swiftFormat: "\(folder)/swift-format")
                        )
                        profiles[bundle.token] = try Fleet.Error.naming("the profile is not written as JSON") { () throws(JSON.Error) in try profile.digest }
                    }
                    let binding = try Fleet.Error.naming("the subject is not written as JSON") { () throws(JSON.Error) in try subject.binding }
                    return .init(
                        policyRevision: policy.revision,
                        binding: .package(binding),
                        format: .init(executable: "\(folder)/swift-format", tool: format.digest),
                        lint: .init(executable: "\(folder)/swiftlint", tool: lint),
                        linter: .init(executable: "\(folder)/linter", tool: linter),
                        directory: File.Directory(try Fleet.Application.Compose.path(folder)),
                        profiles: profiles,
                        verifiedProfiles: policy.bundles.map(\.token)
                    )
                }
            }
        }

        static func measured(
            _ stage: Stage,
            revision: Swift.String,
            policy: Swift.String = "strict",
            repository: Swift.String = "rule-codes/lens",
            isHomeless: Swift.Bool = false,
            exits code: Swift.Int32
        ) async throws -> Stage.Ended {
            let ended = await #expect(processExitsWith: .exitCode(code), observing: [\.standardOutputContent, \.standardErrorContent]) {
                [
                    root = stage.root as Swift.String, revision = revision as Swift.String, policy = policy as Swift.String, repository = repository as Swift.String,
                    isHomeless = isHomeless as Swift.Bool, stated = stage.redirected as [Swift.String: Swift.String]
                ] in
                try await Fleet.Policy.tested.bound {
                    try Stage.enter(root, stated.merging(["XDG_CACHE_HOME": "\(root)/cache"]) { $1 })
                    if isHomeless { for name in ["XDG_CACHE_HOME", "HOME"] { try Environment.write.unset(name) } }
                    var command = Fleet.CI.Command.Source(
                        repository: repository,
                        revision: revision,
                        root: "\(root)/\(Self.lens)",
                        xcodeApplication: isHomeless ? "/Applications/Xcode.app" : "",
                        exitPolicy: policy,
                        inventory: "\(root)/inventory.json",
                        roles: "\(root)/roles.json"
                    )
                    let preparing = try Self.preparing(in: root)
                    try await Fleet.CI.Command.Source.$preparing.withValue(preparing) { try await command.run() }
                }
            }
            let result = try #require(ended)
            return (Swift.String(decoding: result.standardOutputContent, as: Swift.UTF8.self), Swift.String(decoding: result.standardErrorContent, as: Swift.UTF8.self))
        }

        static func head(_ stage: Stage) async throws -> Swift.String {
            try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/\(Self.lens)", "rev-parse", "HEAD"]).out.filter { !$0.isWhitespace }
        }

        static func changed(_ stage: Stage) async throws -> Swift.String {
            try stage.write("// a comment\npublic enum Lens {}\n", to: "\(Self.lens)/Sources/Lens/Lens.swift")
            let identity = ["-c", "user.name=a", "-c", "user.email=a@example.com", "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false"]
            let ran = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/\(Self.lens)"] + identity + ["commit", "-q", "-a", "-m", "2"])
            #expect(ran.code == 0, "\(ran.err)")
            return try await Self.head(stage)
        }

        @Test
        func `a package is measured at its commit, and its report is JSON on standard output and a summary on standard error`() async throws {
            let stage = try await Self.stage()
            let first = try await Self.head(stage)
            let strict = try await Self.measured(stage, revision: first, exits: 1)
            #expect(strict.out.hasPrefix("{\"artifactEvidence\":") && strict.out.hasSuffix("}\n"))
            #expect(strict.err.hasPrefix("rule codes ci source: findings (exit 1)\n"), "\(strict.err)")
            #expect(strict.err.contains("lens.git/Package.swift:2:1: error: [swift-linter "))
            #expect(strict.err.hasSuffix("\nratchet: rule-codes/lens has no earlier commit to compare with\n"))
            #expect(try Fleet.Application.Sweep.Graph.entries(of: "\(stage.root)/cache/rule/source-tools/counts").count == 1)
            let advisory = try await Self.measured(stage, revision: first, policy: "advisory", exits: 0)
            #expect(advisory.err.hasPrefix("rule codes ci source: findings (exit 0)\n"))
        }

        @Test
        func `a rule that finds more than at the first parent fails, and the counts of both commits are kept`() async throws {
            let stage = try await Self.stage()
            let first = try await Self.head(stage)
            let ended = try await Self.measured(stage, revision: try await Self.changed(stage), exits: 1)
            #expect(ended.err.contains("\nratchet: rule-codes/lens has 1 `comment in source` findings, 0 at \(first.prefix(7)). A rule's count doesn't rise.\n"), "\(ended.err)")
            #expect(try Fleet.Application.Sweep.Graph.entries(of: "\(stage.root)/cache/rule/source-tools/counts").count == 2)
        }

        @Test
        func `a report that is incomplete is held to nothing, and a baseline that is incomplete compares nothing`() async throws {
            let broken = try await Self.stage(swiftlint: "echo broken")
            let unmeasured = try await Self.measured(broken, revision: try await Self.changed(broken), exits: 2)
            #expect(unmeasured.err.hasPrefix("rule codes ci source: UNMEASURED, the report is incomplete (exit 2)\n") && !unmeasured.err.contains("ratchet: "), "\(unmeasured.err)")
            let stage = try await Self.stage(swiftlint: "case \"$*$PWD\" in *rule-source-baseline*) echo broken ;; *) echo '[]' ;; esac")
            let first = try await Self.head(stage)
            let ended = try await Self.measured(stage, revision: try await Self.changed(stage), exits: 1)
            #expect(ended.err.hasSuffix("\nratchet: baseline \(first.prefix(7)) of rule-codes/lens could not be measured; nothing was compared\n"), "\(ended.err)")
        }

        @Test
        func `a repository or a revision that names none is refused`() async throws {
            let stage = try await Self.stage()
            for (repository, revision, said) in [("lens", "a", "--repository must be owner/name"), ("rule-codes/lens", "main", "source package revision main is not a commit")] {
                let command = Fleet.CI.Command.Source(
                    repository: repository,
                    revision: revision,
                    root: "\(stage.root)/\(Self.lens)",
                    inventory: "\(stage.root)/inventory.json",
                    roles: "\(stage.root)/roles.json"
                )
                await #expect { try await command.measured() } throws: { "\($0)".contains(said) }
            }
        }

        @Test
        func `without a home the tools stand in the package, and a policy that is none is the strict one`() async throws {
            let stage = try await Self.stage()
            _ = try await Self.measured(stage, revision: try await Self.head(stage), policy: "other", isHomeless: true, exits: 1)
            #expect(try !stage.exists("cache"))
            let made = try await Fleet.Application.Sweep.Lint.run(["find", "\(stage.root)/\(Self.lens)", "-path", "*tools/counts*", "-type", "f"]).out
            #expect(made.split(separator: "\n").count == 1, "\(made)")
        }

        @Test
        func `a fork is measured with its upstream's default traits, and what cannot be read of them is said`() async throws {
            let stage = try await Self.stage()
            try stage.write("// swift-tools-version: 6.0\nlet package = Package(name: \"up\", traits: [.default(enabledTraits: [\"B\", \"A\"]), \"A\", \"B\"])\n", to: "origin/up/up/Package.swift")
            _ = try await stage.repository("origin/up/up", tags: ["1.0.0"])
            func inventory(_ more: Swift.String) throws {
                try stage.write(#"{"placement": [{"repository": "rule-forks/lens", "class": "fork", "visibility": "public"\#(more)}]}"#, to: "inventory.json")
            }
            _ = try await Fleet.Application.Sweep.Lint.run(["ln", "-s", "rule-codes", "\(stage.root)/origin/rule-forks"])
            let head = try await Self.head(stage)
            try inventory("")
            let unknown = try await Self.measured(stage, revision: head, policy: "advisory", repository: "rule-forks/lens", exits: 0).err
            #expect(unknown.hasPrefix("rule codes lint: cannot read an upstream's default traits: "), "\(unknown)")
            try inventory(#", "upstream": "https://github.com/up/up", "matches": "1.0.0""#)
            let read = try await Self.measured(stage, revision: head, policy: "advisory", repository: "rule-forks/lens", exits: 0).err
            #expect(read.contains("rule codes lint: upstream default traits read: A, B\n"), "\(read)")
        }

        @Test
        func `without the pinned tools the command itself says what it lacks`() async throws {
            let stage = try await Self.stage()
            let head = try await Self.head(stage)
            let ended = try await stage.run(
                [
                    "ci", "--", "source", "--repository", "rule-codes/lens", "--revision", head, "--root", "\(stage.root)/\(Self.lens)", "--inventory", "\(stage.root)/inventory.json", "--roles",
                    "\(stage.root)/roles.json",
                ],
                exit: 2,
                environment: ["PATH": "/no", "XDG_CACHE_HOME": "\(stage.root)/cache"]
            )
            #expect(ended.err.contains("rule codes ci source: "), "\(ended.err)")
        }
    }
#endif
