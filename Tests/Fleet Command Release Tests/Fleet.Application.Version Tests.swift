#if Command
    import Fleet_Command_Test_Support
    import Command
    import Environment
    import File_System
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Policy
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Version {
        @Suite(.tested) struct Test {
            static let newest = Swift.String(repeating: "c", count: 40)
            static let middle = Swift.String(repeating: "b", count: 40)
            static let oldest = Swift.String(repeating: "a", count: 40)

            static func lines(built: Swift.String, held: Swift.String? = nil) -> [Swift.String] {
                Fleet.Application.Version.lines(
                    built: built,
                    head: newest,
                    asset: "rule-linux-x86_64",
                    commits: [newest, middle, oldest],
                    held: held
                )
            }

            @Test func `a rule at main's head says so`() {
                let lines = Self.lines(built: Self.newest)
                #expect(lines[0] == "rule \(Self.newest)")
                #expect(lines[1].hasSuffix("this rule is main's head"))
                #expect(lines[2].hasSuffix("this rule is that build"))
            }

            @Test func `a rule behind the release build counts the commits`() {
                let lines = Self.lines(built: Self.oldest)
                #expect(lines[1].hasSuffix("this rule is not main's head"))
                #expect(lines[2].hasSuffix("this rule is 2 commits behind it"))
            }

            @Test func `a rule that does not follow says why`() {
                let lines = Self.lines(built: Self.middle, held: "it runs in CI (CI=true)")
                #expect(lines[2].hasSuffix("this rule is 1 commit behind it"))
                #expect(lines[3] == "this rule does not follow main: it runs in CI (CI=true)")
            }

            @Test func `a rule that no answer reached names what did not answer`() {
                let silent = Fleet.Application.Version.lines(built: "", head: nil, asset: "rule-linux-x86_64", commits: nil, held: nil)
                #expect(
                    silent == [
                        "rule, built without a commit", "main's head: GitHub did not answer",
                        "release build rule-linux-x86_64: its list of commits did not answer",
                        "this rule follows main: at a start, at most once in ten minutes, it takes a newer release build",
                    ]
                )
                #expect(
                    Fleet.Application.Version.lines(built: Self.oldest, head: nil, asset: nil, commits: nil, held: nil)[2]
                        == "release build: none for this platform"
                )
                #expect(Self.lines(built: "x")[2].hasSuffix("this rule's commit is not in its list: a newer or a local build"))
            }

            @Test func `a commit is forty lowercase hexadecimal digits`() {
                #expect(Fleet.Application.Version.Release.commit("0123456789abcdef0123456789abcdef01234567"))
                for text in ["", Swift.String(repeating: "a", count: 39), Swift.String(repeating: "a", count: 41), Swift.String(repeating: "A", count: 40)] {
                    #expect(!Fleet.Application.Version.Release.commit(text))
                }
                for other in ["/", ":", "`", "g"] {
                    #expect(!Fleet.Application.Version.Release.commit(Swift.String(repeating: "a", count: 39) + other))
                }
            }

            #if (os(Linux) && arch(x86_64)) || (os(macOS) && arch(arm64))
                @Test(.hang) func `a rule does not follow from a .build folder, from no path, in CI or without a commit`() async {
                    await #expect(processExitsWith: .success) {
                        try await Fleet.Policy.tested.bound {
                            try Environment.write.unset("CI")
                            typealias Version = Fleet.Application.Version
                            #expect(Version.held(at: "/usr/local/bin/rule", built: Test.newest) == nil)
                            for path in ["/checkout/.build/release/rule", ".build/release/rule"] {
                                #expect(Version.held(at: path, built: Test.newest) == "it runs from a .build folder")
                            }
                            #expect(Version.held(at: "/usr/local/bin/rule", built: Test.newest, asset: nil) == "the release holds no build for this platform")
                            #expect(Version.held(at: nil, built: Test.newest) == "the path it was started by is not known")
                            #expect(Version.held(at: "/usr/local/bin/rule", built: "") == "it was built without a commit")
                            try Environment.write("CI", to: "true")
                            #expect(Version.held(at: "/usr/local/bin/rule", built: Test.newest) == "it runs in CI (CI=true)")
                        }
                    }
                }

                static let curl = """
                    [ -e "$ANSWERS/offline" ] && exit 7
                    case "$*" in
                      *.commits) cat "$ANSWERS/commits";;
                      *-o*) while [ "$1" != -o ]; do shift; done; cat "$ANSWERS/asset" > "$2";;
                    esac
                    """

                private static func stage(asset: Swift.String = "exit 0") throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("curl", Self.curl)
                    try stage.tool("git", "printf '\(newest)\\trefs/heads/main\\n'")
                    for tool in ["xz", "gzip"] {
                        try stage.tool(tool, "for last; do :; done; [ -s \"$last\" ] || exit 1; mv \"$last\" \"${last%.*}\"")
                    }
                    try stage.write("\(newest)\n\(middle)\nno commit\n\(oldest)\n", to: "answers/commits")
                    try stage.write("#!/bin/sh\necho \"new rule $*\"\n\(asset)\n", to: "answers/asset")
                    try stage.write("old", to: "home/rule")
                    return stage
                }

                private static func environment(_ root: Swift.String) -> [Swift.String: Swift.String] {
                    ["ANSWERS": "\(root)/answers", "XDG_CACHE_HOME": "\(root)/cache"]
                }

                @Test(.hang)
                func `the release build's commits and main's head are what the network answers`() async throws {
                    let stage = try Self.stage()
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            typealias Release = Fleet.Application.Version.Release
                            #expect(Release.commits(of: "asset") == [Test.newest, Test.middle, Test.oldest])
                            #expect(Release.head() == Test.newest)
                            try Fleet.Application.Compose.write("nothing\n", at: "\(root)/answers/commits")
                            #expect(Release.commits(of: "asset") == nil)
                            try Fleet.Application.Compose.write("", at: "\(root)/answers/offline")
                            #expect(Release.commits(of: "asset") == nil)
                            try Environment.write("PATH", to: "\(root)/none")
                            #expect(Release.commits(of: "asset") == nil)
                            #expect(Release.head() == nil)
                        }
                    }
                    #expect(try stage.calls.first?.hasSuffix("https://github.com/acme/tool/releases/download/build/asset.commits") == true)
                    #expect(try stage.calls.contains("git ls-remote https://github.com/acme/tool refs/heads/main"))
                }

                @Test(.hang)
                func `the command prints its commit, main's head, the release build and whether it follows`() async throws {
                    let stage = try Self.stage()
                    let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root).merging(["CI": "true"]) { first, _ in first })
                            await Command.main(Fleet.Application.Program.self, initial: .version(.init()), arguments: ["version"])
                        }
                    }
                    let lines = Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self).split(separator: "\n").map(Swift.String.init)
                    let built = Fleet.Application.Version.built
                    let expected = Fleet.Application.Version.lines(
                        built: built,
                        head: Self.newest,
                        asset: Fleet.Application.Version.Release.asset,
                        commits: [Self.newest, Self.middle, Self.oldest],
                        held: built.isEmpty ? "it was built without a commit" : "it runs in CI (CI=true)"
                    )
                    #expect(lines == expected)
                }

                @Test(.hang)
                func `an answer that begins with no commit is no head`() async throws {
                    let stage = try Self.stage()
                    try stage.tool("git", "echo refs/heads/main")
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root)
                            #expect(Fleet.Application.Version.Release.head() == nil)
                        }
                    }
                }

                @Test(.hang)
                func `an installed build replaces the file, can be run and leaves nothing beside it`() async throws {
                    let stage = try Self.stage()
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            try Fleet.Application.Version.Release.install("asset", at: "\(root)/home/rule")
                            let ran = try await Fleet.Application.Sweep.Lint.run(["\(root)/home/rule", "a"])
                            #expect(ran.out == "new rule a\n")
                        }
                    }
                    let left = try await Fleet.Application.Sweep.Lint.run(["ls", "-A", "\(stage.root)/home"])
                    #expect(left.out == "rule\n")
                }

                @Test(.hang)
                func `a build that cannot be downloaded, expanded or put in place is refused, and the old file stays`() async throws {
                    let stage = try Self.stage()
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            func refusal(at path: Swift.String) -> Swift.String {
                                do throws(Fleet.Error) {
                                    try Fleet.Application.Version.Release.install("asset", at: path)
                                    return ""
                                } catch {
                                    return "\(error)"
                                }
                            }
                            #expect(refusal(at: "\(root)/home\0/rule").contains(" is not a path"))
                            try Fleet.Application.Compose.make("\(root)/taken/rule/full")
                            #expect(refusal(at: "\(root)/taken/rule").contains("cannot replace \(root)/taken/rule: "))
                            try Fleet.Application.Compose.write("", at: "\(root)/answers/asset")
                            #expect(refusal(at: "\(root)/home/rule").contains("cannot expand \(root)/home/rule-"))
                            try Fleet.Application.Compose.write("", at: "\(root)/answers/offline")
                            #expect(refusal(at: "\(root)/home/rule").contains("cannot download https://github.com/acme/tool/releases/download/build/asset."))
                        }
                    }
                    #expect(try stage.text("home/rule") == "old")
                    let left = try await Fleet.Application.Sweep.Lint.run(["ls", "-A", "\(stage.root)/home"])
                    #expect(left.out == "rule\n")
                }

                @Test(.hang)
                func `a tool that expands nothing leaves nothing to run, and the old file stays`() async throws {
                    let stage = try Self.stage()
                    for tool in ["xz", "gzip"] { try stage.tool(tool, "exit 0") }
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            let refused = #expect(throws: Fleet.Error.self) { try Fleet.Application.Version.Release.install("asset", at: "\(root)/home/rule") }
                            #expect(refused.map { "\($0)".contains("cannot make \(root)/home/rule-") } == true)
                        }
                    }
                    #expect(try stage.text("home/rule") == "old")
                }

                @Test(.hang)
                func `an installed rule behind the release build takes it, says so and runs the command again`() async throws {
                    let stage = try Self.stage(asset: "exit 3")
                    let result = await #expect(processExitsWith: .exitCode(3), observing: [\.standardErrorContent, \.standardOutputContent]) {
                        [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            Fleet.Application.Version.follow(built: Test.oldest, arguments: ["\(root)/home/rule", "codes", "lint"])
                        }
                    }
                    let ended = try #require(result)
                    #expect(Swift.String(decoding: ended.standardOutputContent, as: Swift.UTF8.self) == "new rule codes lint\n")
                    #expect(
                        Swift.String(decoding: ended.standardErrorContent, as: Swift.UTF8.self)
                            == "rule: \(stage.root)/home/rule was built from aaaaaaaaaaaa; it is now main's release build cccccccccccc\n"
                    )
                }

                @Test(.hang)
                func `a new rule that a signal ends gives the shell's status for it`() async throws {
                    let stage = try Self.stage(asset: "kill -KILL $$")
                    await #expect(processExitsWith: .exitCode(137)) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            Fleet.Application.Version.follow(built: Test.middle, arguments: ["\(root)/home/rule"])
                        }
                    }
                }

                @Test(.hang)
                func `a new rule that cannot be started ends the command`() async throws {
                    let stage = try Self.stage()
                    try stage.write("#!/no/such/interpreter\n", to: "answers/asset")
                    let result = await #expect(processExitsWith: .exitCode(1), observing: [\.standardErrorContent]) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            Fleet.Application.Version.follow(built: Test.oldest, arguments: ["\(root)/home/rule"])
                        }
                    }
                    let said = Swift.String(decoding: try #require(result).standardErrorContent, as: Swift.UTF8.self)
                    #expect(said.contains("rule: cannot run \(stage.root)/home/rule again: "))
                }

                @Test(.hang)
                func `a rule at the release build, one it does not list and one asked before ten minutes passed stay as they are`() async throws {
                    let stage = try Self.stage()
                    let result = await #expect(processExitsWith: .success, observing: [\.standardErrorContent]) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            let arguments = ["\(root)/home/rule"]
                            for built in [Test.newest, Swift.String(repeating: "d", count: 40)] {
                                Fleet.Application.Version.follow(built: built, arguments: arguments)
                                Fleet.Application.Sweep.remove("\(root)/cache")
                            }
                            #expect(Fleet.Application.Version.due())
                            Fleet.Application.Version.follow(built: Test.oldest, arguments: arguments)
                            try Fleet.Application.Compose.write("", at: "\(root)/answers/offline")
                            Fleet.Application.Sweep.remove("\(root)/cache")
                            Fleet.Application.Version.follow(built: Test.oldest, arguments: arguments)
                        }
                    }
                    #expect(try stage.text("home/rule") == "old")
                    #expect(try stage.calls.count { $0.hasPrefix("curl ") } == 3)
                    #expect(try #require(result).standardErrorContent.isEmpty)
                }

                @Test(.hang)
                func `where CI is true, as in a sweep's container, a rule behind the release build asks nothing and stays`() async throws {
                    let stage = try Self.stage()
                    let result = await #expect(processExitsWith: .success, observing: [\.standardErrorContent]) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            try Environment.write("CI", to: "true")
                            Fleet.Application.Version.follow(built: Test.oldest, arguments: ["\(root)/home/rule"])
                        }
                    }
                    #expect(try stage.text("home/rule") == "old")
                    #expect(try stage.calls.isEmpty)
                    #expect(try #require(result).standardErrorContent.isEmpty)
                }

                @Test(.hang)
                func `a build that cannot be taken is named, and the old rule goes on`() async throws {
                    let stage = try Self.stage()
                    try stage.write("", to: "answers/asset")
                    let result = await #expect(processExitsWith: .success, observing: [\.standardErrorContent]) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Fleet.Application.Stage.enter(root, Test.environment(root))
                            Fleet.Application.Version.follow(built: Test.oldest, arguments: ["\(root)/home/rule"])
                        }
                    }
                    let said = Swift.String(decoding: try #require(result).standardErrorContent, as: Swift.UTF8.self)
                    #expect(said.hasPrefix("rule: built from aaaaaaaaaaaa, behind main's release build cccccccccccc, and cannot take it: "))
                    #expect(try stage.text("home/rule") == "old")
                }
            #endif

            #if !os(Windows)
                @Test(.hang)
                func `the path a rule was started by is its argument, or the first folder of PATH that holds it`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("", to: "second/rule")
                    try stage.write("", to: "third/rule")
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            try Environment.write("PATH", to: "\(root)/first::\(root)/second:\(root)/third")
                            #expect(Fleet.Application.Version.installed(as: "rule") == "\(root)/second/rule")
                            #expect(Fleet.Application.Version.installed(as: "./rule") == "./rule")
                            #expect(Fleet.Application.Version.installed(as: "other") == nil)
                            #expect(Fleet.Application.Version.installed(as: "") == nil)
                            #expect(Fleet.Application.Version.installed(as: nil) == nil)
                            try Environment.write.unset("PATH")
                            #expect(Fleet.Application.Version.installed(as: "rule") == nil)
                        }
                    }
                }

                @Test(.hang)
                func `a rule is due once in ten minutes, by the stamp in the cache folder`() async throws {
                    let stage = try Fleet.Application.Stage()
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Policy.tested.bound {
                            typealias Version = Fleet.Application.Version
                            try Environment.write("XDG_CACHE_HOME", to: "relative")
                            try Environment.write("HOME", to: root)
                            #expect(Version.due())
                            #expect(!Version.due())
                            let stamp = try Fleet.Application.Compose.path("\(root)/.cache/rule/followed")
                            #expect(File.System.Stat.exists(at: stamp))
                            for (age, isDue) in [("-10 minutes", true), ("-9 minutes", false), ("+1 hour", true)] {
                                let set = try await Fleet.Application.Sweep.Lint.run(["touch", "-d", age, "\(stamp)"])
                                #expect(set.code == 0)
                                #expect(Version.due() == isDue, "\(age)")
                            }
                            try Environment.write("XDG_CACHE_HOME", to: "\(root)/calls")
                            #expect(Version.due())
                            #expect(Version.due())
                            try Environment.write.unset("XDG_CACHE_HOME")
                            try Environment.write.unset("HOME")
                            #expect(Version.due())
                            #expect(Version.due())
                        }
                    }
                }
            #endif
        }
    }
#endif

#if Command && !os(Windows)
    extension Fleet.Application.Version.Test {
        @Test(.hang, .bug("https://github.com/rule-codes/Issues/issues/442"))
        func `the listing of a rule whose engine is a package of its own holds the engine's tree, at the revision its pin states`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.tool("git", Fleet.Application.Stage.engine)
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(root)
                    let commit = Swift.String(repeating: "c", count: 40)
                    let pinned = Swift.String(repeating: "d", count: 40)
                    let end = Swift.ContinuousClock.now + .seconds(600)
                    func listing() async throws(Fleet.Error) -> Swift.String {
                        try await Fleet.Application.Version.listing(at: commit, in: "\(root)/bare", engine: "leaf", until: end)
                    }
                    let lines = try await listing().split(separator: "\n")
                    #expect(lines.map { $0.hasSuffix("ls-tree -r \(commit) -- Sources Package.swift") } == [true, false])
                    #expect(lines.last?.hasSuffix("ls-tree -r \(pinned) -- Sources Package.swift") == true)
                    try Fleet.Application.Compose.write("", at: "\(root)/unfetched")
                    let unfetched = await #expect(throws: Fleet.Error.self) { try await listing() }
                    #expect(unfetched == .process("leaf at \(pinned) could not be fetched: gone\n"))
                    try Fleet.Application.Compose.write(#"{"pins":[],"version":3}"#, at: "\(root)/resolved")
                    let unpinned = await #expect(throws: Fleet.Error.self) { try await listing() }
                    #expect(unpinned == .configuration("Package.resolved at \(commit) pins no leaf"))
                    Fleet.Application.Sweep.remove("\(root)/resolved")
                    try Fleet.Application.Compose.make("\(root)/resolved")
                    let unstated = await #expect(throws: Fleet.Error.self) { try await listing() }
                    #expect(unstated.map { "\($0)".contains("states no pin of leaf") } == true)
                }
            }
        }
    }
#endif
