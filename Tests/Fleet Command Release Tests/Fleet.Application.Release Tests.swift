#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Clock_Concurrency
    import File_System
    import JSON
    import Package_Manager
    import Package_Manager_Model
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Synchronization
    import Fleet_Test_Support
    import Testing
    import Version

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Release Tests` {
        typealias Release = Fleet.Application.Release

        static func refusals(_ dependencies: Swift.String, after more: Swift.String = "") async throws -> [Swift.String] {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-release-tests", key: "", suffix: "")
            let root = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-release-"))"
            defer { Fleet.Application.Sweep.remove(root) }
            let text = """
                // swift-tools-version: 6.2
                import PackageDescription

                let package = Package(name: "top", traits: ["Extra"], dependencies: [\(dependencies)], targets: [])
                \(more)

                """
            try Fleet.Application.Compose.make(root)
            try Fleet.Application.Compose.write(text, at: "\(root)/Package.swift")
            let evaluation = try Package.Manager().evaluation(at: File.Directory(try Fleet.Application.Compose.path(root)))
            let first = Version.Semantic(major: 0, minor: 1, patch: 0)
            return Release.refusals(
                of: Release.taken(in: [text], evaluated: evaluation),
                versions: ["https://github.com/rule-codes/low": [first], "https://github.com/apple/swift-log": [.init(major: 1, minor: 6, patch: 0)]]
            )
        }

        @Test
        func `a manifest that takes everything by a version that exists is accepted`() async throws {
            let refusals = try await Self.refusals(
                """
                .package(url: "https://github.com/rule-codes/low", .upToNextMinor(from: "0.1.0")),
                .package(url: "https://github.com/apple/swift-log.git", from: "1.6.0"),
                """
            )
            #expect(refusals == [])
        }

        @Test
        func `a branch, a revision and a path are refused, of the fleet and of anyone else`() async throws {
            let commit = Swift.String(repeating: "a", count: 40)
            #expect(
                try await Self.refusals(".package(url: \"https://github.com/apple/swift-log\", branch: \"main\")")
                    == ["its manifest names https://github.com/apple/swift-log by branch: \"main\", not by a version"]
            )
            #expect(
                try await Self.refusals(".package(url: \"https://github.com/rule-codes/low\", revision: \"\(commit)\")")
                    == ["its manifest names https://github.com/rule-codes/low by revision: \"\(commit)\", not by a version"]
            )
            #expect(try await Self.refusals(".package(path: \"../low\")") == ["its manifest names ../low by path: \"../low\", not by a version"])
        }

        @Test
        func `a branch behind a platform condition, a trait or a value of the environment is refused`() async throws {
            let branch = "package.dependencies.append(.package(url: \"https://github.com/rule-codes/low\", branch: \"main\"))"
            let expected = ["its manifest names https://github.com/rule-codes/low by branch: \"main\", not by a version"]
            #expect(try await Self.refusals("", after: "#if os(Windows)\n\(branch)\n#endif") == expected)
            #expect(try await Self.refusals("", after: "if Context.environment[\"RULE_ABSENT\"] != nil { \(branch) }") == expected)
            #expect(
                try await Self.refusals(".package(url: \"https://github.com/rule-codes/low\", branch: \"main\", traits: [.trait(name: \"X\", condition: .when(traits: [\"Extra\"]))])")
                    == expected
            )
        }

        @Test
        func `a version no tag has and no package of the release gets is refused, and so is a repository whose tags are not read`() async throws {
            #expect(
                try await Self.refusals(".package(url: \"https://github.com/rule-codes/low\", .upToNextMinor(from: \"0.2.0\"))")
                    == [
                        "its manifest names https://github.com/rule-codes/low by .upToNextMinor(from: \"0.2.0\"), and no tag has that version and no package of this release gets it"
                    ]
            )
            #expect(
                try await Self.refusals(".package(url: \"https://github.com/apple/absent\", from: \"1.0.0\")")
                    == ["its manifest names https://github.com/apple/absent by from: \"1.0.0\", and the tags of https://github.com/apple/absent cannot be read"]
            )
        }

        @Test
        func `the tags of a remote are versions with a v before them, and with two numbers`() {
            let commit = Swift.String(repeating: "a", count: 40)
            let listing = ["v1.2.3", "2.0", "3.0.0", "nightly"].map { "\(commit)\trefs/tags/\($0)" }.joined(separator: "\n")
            #expect(Release.versions(in: listing).map(\.description).sorted() == ["1.2.3", "2.0.0", "3.0.0"])
        }

        @Test
        func `an address is known in any case, with or without its ending`() {
            for address in ["https://github.com/a/b", "https://GitHub.com/A/b.git", "https://github.com/a/b.git//", "https://github.com/a/b/"] {
                #expect(Release.key(address) == "https://github.com/a/b")
            }
        }

        @Test
        func `the tags of an address the release does not know are read, and one that cannot be read has none`() async throws {
            let stage = try Fleet.Application.Stage()
            _ = try await stage.repository("Low", tags: ["1.2.0", "nightly"])
            func taken(_ address: Swift.String, by requirement: Package.Requirement?) -> Fleet.Composition.Taken { .init(address: address, says: "", requirement: requirement) }
            let version = Version.Semantic(major: 1, minor: 0, patch: 0)
            let read = "file://\(stage.root)/Low"
            let names = [read, "file://\(stage.root)/absent", "https://github.com/rule-codes/known"].map { taken($0, by: .from(version)) }
            let more = [taken("scope.name", by: .from(version)), taken("file:///\(Swift.String(repeating: "a", count: 1 << 20))", by: .from(version)), taken("file://\(stage.root)/Low.git", by: nil)]
            let versions = await Release.tagged(names + more, known: ["https://github.com/rule-codes/known": [version]])
            #expect(versions == ["https://github.com/rule-codes/known": [version], read.lowercased(): [.init(major: 1, minor: 2, patch: 0)]])
        }

        @Test
        func `a package a list gives no version has none to be known by`() throws {
            let form = Fleet.Application.Tag.Release.form(of: [.init(name: "low", sha: "a", role: .row, version: .init(major: 0, minor: 2, patch: 0))])
            #expect(try Release.known(form, releasing: ["low"]) == ["https://github.com/rule-codes/low": [.init(major: 0, minor: 2, patch: 0)]])
            #expect { try Release.known(form, releasing: ["other"]) } throws: { "\($0)".hasPrefix("other has no version: ") }
        }

        @Test
        func `the tags of a plan are made lowest first, and a run that was stopped goes on where it stood`() async throws {
            try await Self.release { root, copies in
                try await Self.plan(in: root)
                let steps = try Release.Step.steps(at: "\(root)/plan.json")
                #expect(steps.map(\.name) == ["low", "middle", "top"])
                let make = Release.Make(into: root, remote: copies)
                try await Self.hook("exit 1", in: "\(copies)/rule-codes/top")
                await #expect(throws: Fleet::Fleet.Error.self) { try await make.made() }
                #expect(try Release.Step.steps(at: "\(root)/made.json").map(\.name) == ["low", "middle"])
                #expect(try await Self.tag("top", in: copies).isEmpty)

                try await Self.hook("exit 0", in: "\(copies)/rule-codes/top")
                let resumed = try await make.made()
                #expect(resumed.new == 1)
                #expect(resumed.held == 2)
                for step in steps { #expect(try await Self.tag(step.name, in: copies) == step.release) }

                Fleet.Application.Sweep.remove("\(root)/made.json")
                let again = try await make.made()
                #expect(again.new == 0)
                #expect(again.held == 3)
            }
        }

        @Test
        func `a remote at its limit is waited for, and its tag is then made`() async throws {
            try await Self.release { root, copies in
                try await Self.plan(in: root)
                try await Self.hook("[ -e limited ] && exit 0; touch limited; echo 'You have exceeded a secondary rate limit' >&2; exit 1", in: "\(copies)/rule-codes/low")
                let clock = Immediate()
                let made = try await Release.Make(into: root, remote: copies).made(clock: clock)
                #expect(made.new == 3)
                #expect(clock.slept.withLock { $0 } == [.seconds(60)])
            }
        }

        @Test
        func `a tag at another commit stops the run and is not moved`() async throws {
            try await Self.release { root, copies in
                try await Self.plan(in: root)
                let main = try await Release.Derived.git(["-C", "\(copies)/rule-codes/middle", "rev-parse", "main"])
                _ = try await Release.Derived.git(["-C", "\(copies)/rule-codes/middle", "tag", "0.1.0", "main"])
                await #expect(throws: Fleet::Fleet.Error.self) { try await Release.Make(into: root, remote: copies).made() }
                #expect(try await Self.tag("middle", in: copies) == main)
                #expect(try await Self.tag("top", in: copies).isEmpty)
            }
        }

        @Test
        func `tags are made on this machine alone`() async throws {
            for remote in ["https://github.com", "git@github.com:", "ssh://github.com", "github.com", "", "/no/such/directory"] {
                await #expect(throws: Fleet::Fleet.Error.self) { try await Release.Make.local(remote) }
            }
            #expect(Release.Make.isLimited("remote: You have exceeded a secondary rate limit."))
            #expect(!Release.Make.isLimited("remote: error: GH013: Repository rule violations found"))
        }

        @Test
        func `no plan is made of a list that is not ready or not the one the sweeps measured`() async throws {
            try await Self.release { root, _ in
                let list = try Release.list(at: "\(root)/list.json")
                #expect(Release.Plan.differences(between: list, and: list) == [])
                let other = try Sweep::Sweep.List(Swift.Array(list.entries.dropFirst()))
                #expect(Release.Plan.differences(between: list, and: other) == ["low: the list names it, and the sweeps did not measure it"])
                try Fleet.Application.Compose.write("[]", at: "\(root)/ready.json")
                let ready = try await Release.Plan(
                    list: "\(root)/list.json",
                    measured: "\(root)/list.json",
                    ready: "\(root)/ready.json",
                    into: root,
                    site: "\(root)/site"
                ).planned()
                #expect(!ready)
                #expect(!File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/plan.json")))
            }
        }

        @Test
        func `the same list gives the same release commits, whose README and manifest name the version`() async throws {
            try await Self.release { root, _ in
                let list = try Release.list(at: "\(root)/list.json")
                let first = try await Release.Derived(list, in: "\(root)/first", site: "\(root)/site")
                let second = try await Release.Derived(list, in: "\(root)/second", site: "\(root)/site")
                #expect(first.refusals.isEmpty)
                #expect(first.steps == second.steps)
                for file in ["Package.swift", "README.md"] {
                    let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(root)/first/fleet/middle/\(file)"))
                    #expect(text.contains(".upToNextMinor(from: \"0.1.0\")"))
                    #expect(!text.contains("branch:"))
                }
            }
        }
    }

    extension `Fleet.Application.Release Tests` {
        final class Immediate: Swift.Clock {
            let now = Clock::Clock.Immediate().now
            let slept = Mutex<[Swift.Duration]>([])

            var minimumResolution: Swift.Duration { .zero }

            func sleep(until deadline: Clock::Clock.Immediate.Instant, tolerance: Swift.Duration?) async throws {
                slept.withLock { $0.append(now.duration(to: deadline)) }
            }
        }

        static func release(_ body: (_ root: Swift.String, _ copies: Swift.String) async throws -> Void) async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-release-tests", key: "", suffix: "")
            let root = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-release-"))"
            defer { Fleet.Application.Sweep.remove(root) }
            var entries: [Sweep::Sweep.List.Entry] = []
            for (name, dependency) in [("low", ""), ("middle", "low"), ("top", "middle")] {
                let site = "\(root)/site/rule-codes"
                _ = try await Script.package(name, taking: dependency, in: "\(site)")
                try Fleet.Application.Compose.write(
                    """
                    # \(name)

                    ## Install

                    - `.package(url: "https://github.com/rule-codes/\(name)", branch: "main")`
                    - `.product(name: "\(name)_module", package: "\(name)")`

                    """,
                    at: "\(site)/\(name)/README.md"
                )
                let sha = try await Script.commit(in: "\(site)/\(name)")
                entries.append(try .init(json: .object([("name", .string(name)), ("sha", .string(sha)), ("role", .string("row")), ("version", .string("0.1.0"))])))
                try Fleet.Application.Compose.make("\(root)/remote/rule-codes")
                _ = try await Release.Derived.git(["clone", "--quiet", "--bare", "\(site)/\(name)", "\(root)/remote/rule-codes/\(name)"])
            }
            try Fleet.Application.Compose.write(try Sweep::Sweep.List(entries).text, at: "\(root)/list.json")
            let copies = try Fleet.Application.Tag.root("\(root)/remote")
            try await body(try Fleet.Application.Tag.root(root), copies)
        }

        static func plan(in root: Swift.String) async throws {
            let rows = try Release.list(at: "\(root)/list.json").repositories.map { entry in
                "{\"repository\": \"rule-codes/\(entry.name)\", \"head\": \"\(entry.commit)\", \"ready\": true, \"missing\": []}"
            }
            try Fleet.Application.Compose.write("[\(rows.joined(separator: ","))]", at: "\(root)/ready.json")
            let planned = try await Release.Plan(
                list: "\(root)/list.json",
                measured: "\(root)/list.json",
                ready: "\(root)/ready.json",
                into: root,
                site: "\(root)/site"
            ).planned()
            #expect(planned)
        }

        static func hook(_ body: Swift.String, in repository: Swift.String, named name: Swift.String = "pre-receive") async throws {
            let hook = "\(repository)/hooks/\(name)"
            try Fleet.Application.Compose.make("\(repository)/hooks")
            try Fleet.Application.Compose.write("#!/bin/sh\n\(body)\n", at: "\(hook).sh")
            let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "cp \"$1.sh\" \"$1\" && chmod +x \"$1\"", "sh", hook])
            #expect(made.code == 0, "\(made.err)")
            _ = try await Release.Derived.git(["-C", repository, "config", "core.hooksPath", "\(repository)/hooks"])
        }

        static func tag(_ name: Swift.String, in copies: Swift.String) async throws -> Swift.String {
            let listed = try await Release.Derived.git(["ls-remote", "\(copies)/rule-codes/\(name)", "refs/tags/0.1.0"])
            return listed.split(separator: "\t").first.map(Swift.String.init) ?? ""
        }
    }
#endif
