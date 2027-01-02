#if Command
    import Fleet_Command_Test_Support
    import Command
    import File_System
    import Git
    import Fleet
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Fork.Follow Tests` {
        struct Fixture {
            let root: File.Directory
            let upstream: Swift.String
            let fork: Swift.String

            static let manifest = """
                // swift-tools-version: 6.0
                import PackageDescription
                let package = Package(name: "box", targets: [.target(name: "Box"), .testTarget(name: "BoxTests")])

                """

            init() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-follow-tests", key: "", suffix: "")
                root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-follow-tests-"))
                upstream = "\(root.path)/upstream"
                fork = "\(root.path)/fork"
                try Fleet.Application.Compose.make(upstream)
                try await git(["init", "--quiet", "--initial-branch", "main"], at: upstream)
                try await git(["config", "core.hooksPath", "/dev/null"], at: upstream)
                for version in ["0.9.0", "1.0.0"] {
                    try write(["Package.swift": Self.manifest, "Sources/Box/A.swift": version, "Sources/Box/B.swift": "1", "Tests/BoxTests/A.swift": version], at: upstream)
                    try await commit(version, at: upstream)
                    try await git(["tag", version], at: upstream)
                }
                try await git(["clone", "--quiet", "--no-tags", upstream, fork], at: "\(root.path)")
                try await git(["config", "core.hooksPath", "/dev/null"], at: fork)
                try await git(["remote", "set-url", "origin", "https://github.com/rule-forks/outside-box"], at: fork)
                try write(["Package.swift": Self.manifest + "// the fork's\n", "Sources/Box/A.swift": "own"], at: fork)
                try await commit("Give Box 1.0.0", at: fork)
                let changed = Self.manifest.replacing(".target(name: \"Box\")", with: ".target(name: \"Box\"), .target(name: \"New\")")
                try write(["Package.swift": changed, "Sources/Box/A.swift": "2", "Sources/Box/B.swift": "2", "Sources/New/N.swift": "1", "Tests/BoxTests/A.swift": "2"], at: upstream)
                try await commit("1.1.0", at: upstream)
                try await git(["tag", "--annotate", "--message", "1.1.0", "v1.1.0"], at: upstream)
                let row = #"{"repository":"rule-forks/outside-box","class":"fork","upstream":"\#(upstream)","matches":"1.0.0"}"#
                try Fleet.Application.Compose.write(#"{"placement":[\#(row)]}"#, at: "\(root.path)/placement.json")
            }

            func write(_ files: [Swift.String: Swift.String], at directory: Swift.String) throws {
                for (path, text) in files {
                    try Fleet.Application.Compose.make("\(directory)/\(path.split(separator: "/").dropLast().joined(separator: "/"))")
                    try Fleet.Application.Compose.write(text, at: "\(directory)/\(path)")
                }
            }

            func commit(_ message: Swift.String, at directory: Swift.String) async throws {
                try await git(["add", "--all"], at: directory)
                try await git(["commit", "--quiet", "--message", message], at: directory)
            }

            @discardableResult
            func git(_ arguments: [Swift.String], at directory: Swift.String) async throws -> Swift.String {
                let identity = ["-c", "user.name=Rule Tests", "-c", "user.email=workspace@swift.institute"]
                let result = try await Fleet.Application.Sweep.Lint.run(["git", "-C", directory] + identity + arguments)
                #expect(result.code == 0, "git \(arguments): \(result.err)")
                return result.out.split(separator: "\n").joined(separator: "\n")
            }

            func follow(_ tag: Swift.String) async throws -> [Swift.String] {
                try await git(["config", "user.name", "Rule Tests"], at: fork)
                try await git(["config", "user.email", "workspace@swift.institute"], at: fork)
                return try await Fleet.Application.Fork.Follow(tag: tag, work: "\(root.path)/work", inventory: "\(root.path)/placement.json").follow(fork)
            }

            func text(_ path: Swift.String) -> Swift.String? { Fleet.CI.Command.text(atPath: "\(fork)/\(path)") }

            func refused(_ tag: Swift.String, saying words: Swift.String) async throws {
                let before = try await git(["for-each-ref"], at: fork)
                let error = await #expect(throws: Fleet.Error.self) { try await follow(tag) }
                #expect(error.map { "\($0)".contains(words) } == true, "\(tag): \(Swift.String(describing: error))")
                #expect(try await git(["for-each-ref"], at: fork) == before)
            }
        }

        @Test func `a new tag gives the upstream's tests and unchanged sources, the fork's own sources, and one merge commit on both histories`() async throws {
            let fixture = try await Fixture()
            defer { try? fixture.root.delete.recursive() }
            let head = try await fixture.git(["rev-parse", "HEAD"], at: fixture.fork)
            let tagged = try await fixture.git(["rev-parse", "v1.1.0^{commit}"], at: fixture.upstream)
            let lines = try await fixture.follow("1.1.0")
            #expect(fixture.text("Tests/BoxTests/A.swift") == "2")
            #expect(fixture.text("Sources/Box/A.swift") == "own")
            #expect(fixture.text("Sources/Box/B.swift") == "2")
            #expect(fixture.text("Sources/New/N.swift") == "1")
            #expect(fixture.text("Package.swift") == Fixture.manifest + "// the fork's\n")
            #expect(try await fixture.git(["rev-parse", "HEAD^1", "HEAD^2"], at: fixture.fork) == "\(head)\n\(tagged)")
            #expect(try await fixture.git(["status", "--porcelain"], at: fixture.fork).isEmpty)
            #expect(try await fixture.git(["tag"], at: fixture.fork).isEmpty)
            #expect(try await fixture.git(["for-each-ref", "refs/rule"], at: fixture.fork).isEmpty)
            #expect(lines.contains("  target New: added"))
            #expect(lines.contains { $0.hasPrefix("diff --git a/Package.swift b/Package.swift\n") && !$0.hasSuffix("\n") })
            #expect(lines.contains("  Sources/Box/A.swift"))
            #expect(lines.contains { $0.contains("state \(tagged) in census as the baseline of the version 1.1.0") })
            let matched = lines.firstIndex { $0.contains("state 1.1.0 in census as the version the fork matches") }
            let pushed = lines.firstIndex { $0.contains("push") }
            #expect(matched != nil)
            if let matched, let pushed { #expect(matched < pushed) }
            let after = try await fixture.git(["rev-parse", "HEAD"], at: fixture.fork)
            #expect(lines.contains("made the merge commit \(after); `git reset --hard \(head)` takes it back"))
            #expect(try await fixture.follow("v1.1.0").contains { $0.hasSuffix("no commit was made") })
            #expect(try await fixture.git(["rev-parse", "HEAD"], at: fixture.fork) == after)
        }

        @Test func `a checkout that is not clean, a tag the upstream has not and a tag that is not newer are refused`() async throws {
            let fixture = try await Fixture()
            defer { try? fixture.root.delete.recursive() }
            try await fixture.refused("1.2.0", saying: "has no tag 1.2.0")
            try await fixture.refused("0.9.0", saying: "0.9.0 is not newer")
            try await fixture.refused("v1.0.0", saying: "v1.0.0 is not newer")
            try fixture.write(["Sources/Box/C.swift": "1"], at: fixture.fork)
            try await fixture.refused("1.1.0", saying: "is not clean")
        }

        @Test func `a pre-release is older than its release, and a number is compared as a number`() {
            typealias Follow = Fleet.Application.Fork.Follow
            #expect(!Follow.isNewer("2.0.0-beta.1", than: "2.0.0"))
            #expect(Follow.isNewer("v1.10.0", than: "1.9.3"))
            #expect(Follow.isNewer("1.2", than: "1.1"))
        }
    }

    extension `Fleet.Application.Fork.Follow Tests` {
        @Test func `a version that is no semantic one is compared by its numbers, and one v before it is left out`() {
            typealias Follow = Fleet.Application.Fork.Follow
            #expect(Follow.isNewer("release-10", than: "release-9"))
            #expect(!Follow.isNewer("release-9", than: "release-9"))
            #expect(["v1.2.0", "1.2.0", "vv1", ""].map(Follow.plain) == ["1.2.0", "1.2.0", "v1", ""])
        }

        @Test func `the command takes a tag, a folder for its work and an inventory`() throws {
            let follow = try Command.parse(Fleet.Application.Fork.Follow.self, from: ["1.2.0", "--work", "w", "--inventory", "i"], initial: .init())
            #expect([follow.tag, follow.work, follow.inventory] == ["1.2.0", "w", "i"])
            #expect(Fleet.Application.Fork.Follow.configuration.name == "follow")
        }

        @Test func `the files are handed to git in batches of 200, in order`() {
            let batches = Fleet.Application.Fork.Follow.Checkout.batches(of: Swift.Array(0..<401))
            #expect(batches.map(\.count) == [200, 200, 1])
            #expect(batches.flatMap { $0 } == Swift.Array(0..<401))
            #expect(Fleet.Application.Fork.Follow.Checkout.batches(of: [Swift.Int]()).isEmpty)
        }

        @Test func `a rename is read from the pairs git names, and a path that no checkout can hold is left out`() {
            typealias Checkout = Fleet.Application.Fork.Follow.Checkout
            #expect(Checkout.renames(in: "R100\0a\0b\0R090\0../c\0d\0R080\0e\0f/g\0") == ["a": "b", "e": "f/g"])
            #expect(Checkout.renames(in: "R100\0a\0").isEmpty)
        }

        @Test func `a tree with a path no checkout can hold, and a checkout whose index is broken, are refused`() async throws {
            let fixture = try await Fixture()
            defer { try? fixture.root.delete.recursive() }
            let checkout = Fleet.Application.Fork.Follow.Checkout(root: fixture.fork, index: "\(fixture.root.path)/index")
            let made = try await Fleet.Application.Sweep.Lint.run([
                "sh", "-c", #"cd "$0" && printf '100644 blob %s\t..\n' "$(git rev-parse HEAD:Package.swift)" | git mktree"#, fixture.fork,
            ])
            let error = await #expect(throws: Fleet.Error.self) { try await checkout.files(at: Swift.String(made.out.prefix { !$0.isWhitespace })) }
            #expect(error?.description.contains("lists a path at ") == true)
            try Fleet.Application.Compose.write("no index", at: "\(fixture.fork)/.git/index")
            try await fixture.refused("1.1.0", saying: "cannot read the Git checkout at ")
        }

        @Test func `the message and the steps name the tag, the commit and what is left to do`() {
            typealias Follow = Fleet.Application.Fork.Follow
            #expect(
                Follow.message("v1.1.0", "abc") == """
                    Follow the upstream's v1.1.0

                    Tests, new source files and files this fork had left unchanged are
                    the upstream's at abc.
                    Every file this fork replaced, added or removed stays as it was.
                    """
            )
            let steps = Follow.next(tag: "v1.1.0", commit: "abc", applying: false)
            #expect(
                steps == [
                    "next:", "  1. state abc in census as the baseline of the version 1.1.0",
                    "  2. state 1.1.0 in census as the version the fork matches (`matches`), since the check judges the version stated there", "  3. push",
                    "  4. read the fork's check on that push: each gap it names is work on the fork",
                ]
            )
            let applying = Follow.next(tag: "1.1.0", commit: "abc", applying: true)
            #expect(applying.count == 6)
            #expect(applying[1] == "  1. apply the upstream's changes to its manifest to Package.swift, and commit")
        }

        @Test func `what the upstream renamed and removed is told, a manifest it left alone is no step, and the scratch files go`() async throws {
            let fixture = try await Fixture()
            defer { try? fixture.root.delete.recursive() }
            _ = try await fixture.follow("1.1.0")
            try await fixture.git(["mv", "Sources/Box/B.swift", "Sources/Box/C.swift"], at: fixture.upstream)
            try await fixture.git(["rm", "--quiet", "Tests/BoxTests/A.swift"], at: fixture.upstream)
            try fixture.write(["Tests/BoxTests/B.swift": "3"], at: fixture.upstream)
            try await fixture.commit("1.2.0", at: fixture.upstream)
            try await fixture.git(["tag", "1.2.0"], at: fixture.upstream)
            let row = #"{"repository":"rule-forks/outside-box","class":"fork","upstream":"\#(fixture.upstream)","matches":"1.1.0"}"#
            try Fleet.Application.Compose.write(#"{"placement":[\#(row)]}"#, at: "\(fixture.root.path)/placement.json")
            let lines = try await fixture.follow("1.2.0")
            #expect(lines.contains("  Sources/Box/B.swift (removed here too; the upstream renamed it to Sources/Box/C.swift)"))
            #expect(lines.contains("the upstream's manifest: no change"))
            #expect(!lines.contains { $0.contains("apply the upstream's changes") })
            #expect(lines.contains("files after it: 5, of which 3 are the upstream's at 1.2.0 and 2 the fork's own"))
            #expect(fixture.text("Sources/Box/B.swift") == nil)
            #expect(fixture.text("Sources/Box/C.swift") == "2")
            #expect(fixture.text("Tests/BoxTests/A.swift") == nil)
            #expect(fixture.text("Tests/BoxTests/B.swift") == "3")
            let message = try await fixture.git(["log", "-1", "--format=%s"], at: fixture.fork)
            #expect(message == "Follow the upstream's 1.2.0")
            #expect(try await fixture.git(["ls-files", "--others"], at: fixture.fork).isEmpty)
            let work = try File.Directory.Contents.list(at: File.Directory(File.Path("\(fixture.root.path)/work/rule-forks-outside-box")))
            #expect(work.isEmpty)
        }

        @Test func `a checkout with a part of its history, and one that shares no commit with the upstream, are refused`() async throws {
            let fixture = try await Fixture()
            defer { try? fixture.root.delete.recursive() }
            let head = try await fixture.git(["rev-parse", "HEAD"], at: fixture.fork)
            try Fleet.Application.Compose.write("\(head)\n", at: "\(fixture.fork)/.git/shallow")
            try await fixture.refused("1.1.0", saying: "holds only a part of its history")
            try await fixture.git(["update-ref", "-d", "refs/none"], at: fixture.fork)
            Fleet.Application.Sweep.remove("\(fixture.fork)/.git/shallow")
            try await fixture.git(["checkout", "--quiet", "--orphan", "alone"], at: fixture.fork)
            try await fixture.commit("alone", at: fixture.fork)
            try await fixture.refused("1.1.0", saying: "is no fork of it that can follow a tag")
        }

        @Test func `an upstream that cannot be reached is named with what git says, not as a tag it lacks`() async throws {
            let fixture = try await Fixture()
            defer { try? fixture.root.delete.recursive() }
            let checkout = Fleet.Application.Fork.Follow.Checkout(root: fixture.fork, index: "\(fixture.root.path)/index")
            let error = await #expect(throws: Fleet.Error.self) { try await checkout.commit(at: "v2", of: "\(fixture.root.path)/none") }
            #expect(error?.description.hasPrefix("cannot fetch the tag v2 of \(fixture.root.path)/none: ") == true)
            let absent = await #expect(throws: Fleet.Error.self) { try await checkout.commit(at: "v2", of: fixture.upstream) }
            #expect(absent == .repository("\(fixture.upstream) has no tag 2 or v2"))
            let failed = await #expect(throws: Fleet.Error.self) { try await checkout.files(at: "none") }
            #expect(failed?.description.hasPrefix("git ls-tree -r -z --full-tree failed: ") == true)
            #expect(try await checkout.commit(at: "v1.0.0", of: fixture.upstream) == fixture.git(["rev-parse", "1.0.0^{commit}"], at: fixture.upstream))
        }

        @Test func `more files than one call of git takes are all merged`() async throws {
            let fixture = try await Fixture()
            defer { try? fixture.root.delete.recursive() }
            let count = 201
            let old = Swift.Dictionary(uniqueKeysWithValues: (0..<count).map { ("Old/\($0)", "\($0)") })
            let new = Swift.Dictionary(uniqueKeysWithValues: (0..<count).map { ("New/\($0)", "\($0)") })
            try fixture.write(old, at: fixture.fork)
            try await fixture.commit("old", at: fixture.fork)
            let head = try await fixture.git(["rev-parse", "HEAD"], at: fixture.fork)
            try await fixture.git(["rm", "--quiet", "-r", "Old"], at: fixture.fork)
            try fixture.write(new, at: fixture.fork)
            try await fixture.commit("new", at: fixture.fork)
            let wanted = try await fixture.git(["rev-parse", "HEAD"], at: fixture.fork)
            try await fixture.git(["reset", "--quiet", "--hard", head], at: fixture.fork)
            for (key, value) in [("user.name", "Rule Tests"), ("user.email", "workspace@swift.institute")] { try await fixture.git(["config", key, value], at: fixture.fork) }

            let checkout = Fleet.Application.Fork.Follow.Checkout(root: fixture.fork, index: "\(fixture.root.path)/index")
            let (from, tree) = (try await checkout.files(at: head), try await checkout.files(at: wanted))
            let merged = try await checkout.merge(wanted, into: head, from: from, as: tree, message: "merge")
            #expect(try await fixture.git(["rev-parse", "HEAD"], at: fixture.fork) == merged)
            #expect(try await fixture.git(["diff", "--name-only", merged, wanted], at: fixture.fork).isEmpty)

            try fixture.write(["Old/0": "in the way"], at: fixture.fork)
            let error = await #expect(throws: Fleet.Error.self) { try await checkout.merge(wanted, into: merged, from: tree, as: from, message: "back") }
            #expect(error?.description.hasPrefix("git merge --ff-only ") == true)
        }

        #if !os(Windows)
            @Test func `the command prints the lines of the checkout it stands in`() async throws {
                let fixture = try await Fixture()
                defer { try? fixture.root.delete.recursive() }
                try await fixture.git(["config", "user.name", "Rule Tests"], at: fixture.fork)
                try await fixture.git(["config", "user.email", "workspace@swift.institute"], at: fixture.fork)
                let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = "\(fixture.root.path)" as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Scene(root: root).enter("fork")
                        var follow = Fleet.Application.Fork.Follow(tag: "1.1.0", work: "\(root)/work", inventory: "\(root)/placement.json")
                        try await follow.run()
                    }
                }
                let out = Swift.String(decoding: try #require(result).standardOutputContent, as: UTF8.self)
                #expect(out.hasPrefix("rule codes fork follow: rule-forks/outside-box from \(fixture.upstream) 1.0.0 to 1.1.0, commit "))
            }
        #endif
    }
#endif
