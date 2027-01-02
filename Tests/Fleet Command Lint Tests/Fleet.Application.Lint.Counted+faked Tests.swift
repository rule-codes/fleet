#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Environment
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Lint.Counted {
        @Suite(.hang) struct `Faked Test` {
            typealias Counted = Fleet.Application.Lint.Counted
            typealias Checkout = Fleet.Application.Lint.Counted.Checkout
            typealias Stage = Fleet.Application.Stage

            static let subject = "rule codes lint: hand-written allocation counts"

            static func stage(swift: Swift.String = "", swiftc: Swift.String = "", failing verb: Swift.String = "no-verb") async throws -> Stage {
                let stage = try Stage()
                let manifest = """
                    // swift-tools-version: 6.2
                    import PackageDescription
                    let package = Package(
                        name: "core",
                        products: [.library(name: "Core", targets: ["Core"]), .library(name: "Bare", targets: ["Bare"]), .library(name: "Core Test Support", targets: ["Core Test Support"])],
                        targets: [.target(name: "Core"), .target(name: "Bare"), .target(name: "Core Test Support")]
                    )

                    """
                try stage.write(manifest, to: "core/Package.swift")
                try stage.write(".build\n", to: "core/.gitignore")
                try stage.write("public enum Core {}\n", to: "core/Sources/Core/Core.swift")
                try stage.write("public enum Gone {}\n", to: "core/Sources/Core/Deep/Gone.swift")
                try stage.write("public enum Bare {}\n", to: "core/Sources/Bare/Bare.swift")
                try stage.write("module CShims {}\n", to: "core/Sources/CShims/include/module.modulemap")
                try stage.write("import Core\n", to: "core/Tests/Allocations/Core/Core Tests.swift")
                _ = try await stage.repository("core")
                _ = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/core", "update-ref", "refs/remotes/origin/main", "HEAD"])
                try stage.write("public enum Core { case one }\n", to: "core/Sources/Core/Core.swift")
                let show = """
                    case "$*" in *--show-bin-path*) echo "building"; echo '\(stage.root)/built'; exit 0;; esac
                    """
                try stage.tool("swift", swift + "\n" + show)
                try stage.tool("swiftc", "\(swiftc)\nexit 0")
                let git = "case \"$*\" in *\(verb)*) echo refused >&2; exit 1;; esac\nexec '\(Git.Client.installed)' \"$@\""
                try await stage.program("#!/bin/sh\n\(git)\n", at: "git")
                try stage.write("", to: "built/Core.swiftmodule")
                return stage
            }

            static func expect(_ expected: Counted, in stage: Stage, sourceLocation: SourceLocation = #_sourceLocation) async {
                let (root, failing, notes) = (stage.root, expected.failing, expected.notes)
                await #expect(processExitsWith: .success, sourceLocation: sourceLocation) {
                    [root = root as Swift.String, failing = failing as [Swift.String], notes = notes as [Swift.String]] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Stage.enter(root)
                        let counted = await Counted.measure(at: try Fleet.Application.Compose.path("\(root)/core"), git: Git.Client(executable: "\(root)/git"))
                        #expect(counted.failing == failing)
                        #expect(counted.notes == notes)
                    }
                }
            }

            static func error(_ message: Swift.String) -> Swift.String { #"case "$*" in *-typecheck*) echo "Core Tests.swift:1:2: error: \#(message)" >&2; exit 1;; esac"# }

            @Test
            func `a change that no count uses compiles nothing, and one that keeps the counts says nothing`() async throws {
                let kept = try await Self.stage()
                await Self.expect(.init(), in: kept)
                let calls = try kept.calls
                #expect(calls.count { $0.hasPrefix("swiftc -emit-module") } == 1)
                let typecheck = try #require(calls.last)
                let core = "\(kept.root)/core"
                #expect(typecheck.hasPrefix("swiftc -typecheck -parse-as-library -swift-version 6 -suppress-warnings -diagnostic-style llvm -module-name Core_Allocations "))
                #expect(
                    typecheck.hasSuffix(
                        "-I \(kept.root)/built -I \(kept.root)/built/Modules -I \(core)/.build/hand-counts/stand -I \(core)/Sources/CShims/include "
                            + "\(core)/.build/hand-counts/stand/Allocations.swift \(core)/Tests/Allocations/Core/Core Tests.swift"
                    )
                )
                let other = try await Self.stage()
                try other.write("public enum Core {}\n", to: "core/Sources/Core/Core.swift")
                try other.write("public enum Bare { case one }\n", to: "core/Sources/Bare/Bare.swift")
                await Self.expect(.init(), in: other)
                #expect(try other.calls.isEmpty)
            }

            @Test
            func `a benchmark module that the build made is used as it is`() async throws {
                let stage = try await Self.stage()
                try stage.write("", to: "built/Modules/Benchmark.swiftmodule")
                await Self.expect(.init(), in: stage)
                #expect(try stage.calls.allSatisfy { !$0.contains("-emit-module") })
            }

            @Test
            func `an error that origin/main has not is a failure, each once, and what it has too is a note`() async throws {
                let body = """
                    case "$*" in
                      *hand-counts/base*-typecheck* | *-typecheck*hand-counts/base*) echo "$ROOT/core/.build/hand-counts/base/Core.swift:1:2: error: old" >&2; exit 1;;
                      *-typecheck*) for word in new new old; do echo "$ROOT/core/Core.swift:1:2: error: $word" >&2; done; echo 'x: error: y' >&2; exit 1;;
                    esac
                    """
                let stage = try await Self.stage()
                try stage.tool("swiftc", body.replacing("$ROOT", with: stage.root))
                try stage.write("{}", to: "core/Package.resolved")
                await Self.expect(
                    .init(
                        failing: ["Core.swift:1:2: error: [hand count] this change breaks a hand-written allocation count: new"],
                        notes: ["Core.swift:1:2: note: [hand count] it did not compile at origin/main either: old"]
                    ),
                    in: stage
                )
                #expect(try stage.text("core/.build/hand-counts/base/Package.resolved") == "{}")
                #expect(try stage.calls.contains("swift build --package-path \(stage.root)/core/.build/hand-counts/base --target Core --enable-all-traits"))
                await Self.expect(
                    .init(
                        failing: ["Core.swift:1:2: error: [hand count] this change breaks a hand-written allocation count: new"],
                        notes: ["Core.swift:1:2: note: [hand count] it did not compile at origin/main either: old"]
                    ),
                    in: stage
                )
            }

            @Test
            func `what cannot be compiled is a note with its cause, never a failure`() async throws {
                func note(_ said: Swift.String) -> Counted { .init(notes: ["\(Self.subject): \(said)"]) }
                let stale = try await Self.stage()
                Fleet.Application.Sweep.remove("\(stale.root)/built/Core.swiftmodule")
                await Self.expect(note("those of Core were not compiled, for the build is older than Core; run swift build and lint again"), in: stale)

                let unbuilt = try await Self.stage(swift: "echo broken >&2; exit 3")
                await Self.expect(note("nothing was compiled: swift build --show-bin-path ended with 3: broken\n"), in: unbuilt)

                let missing = try await Self.stage(swiftc: Self.error("no such module 'Core'"))
                await Self.expect(note("those of Core were not compiled: no such module 'Core'"), in: missing)

                let unmade = try await Self.stage(swiftc: #"case "$*" in *-emit-module*) echo no >&2; exit 1;; esac"#)
                await Self.expect(note("nothing was compiled: the module Benchmark was not made: no\n"), in: unmade)

                let crashed = try await Self.stage(swiftc: #"case "$*" in *-typecheck*) echo crashed >&2; exit 4;; esac"#)
                await Self.expect(note("nothing was compiled: swiftc -typecheck ended with 4: crashed\n"), in: crashed)
            }

            @Test
            func `two targets that both fail are held against one checkout of origin/main, and a change of a support target reaches its users`() async throws {
                let old = #"case "$*" in *-typecheck*) echo "Same.swift:1:2: error: old" >&2; exit 1;; esac"#
                let stage = try await Self.stage(swiftc: old)
                try stage.write("import Core\nimport Core_Test_Support\n", to: "core/Tests/Allocations/Bare/Bare Tests.swift")
                try stage.write("public enum Support {}\n", to: "core/Sources/Core Test Support/Support.swift")
                _ = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/core", "add", "--all"])
                for module in ["Bare", "Core_Test_Support"] { try stage.write("", to: "built/\(module).swiftmodule") }
                let checkout = Checkout(root: "\(stage.root)/core")
                #expect(try checkout.targets(changed: ["Sources/Core Test Support/Support.swift"]).map(\.name) == ["Bare"])
                let note = "Same.swift:1:2: error: [hand count] this change breaks a hand-written allocation count: old"
                let known = "Same.swift:1:2: note: [hand count] it did not compile at origin/main either: old"
                await Self.expect(.init(failing: [note], notes: [known]), in: stage)
                #expect(try stage.calls.count { $0.contains("hand-counts/base --target") } == 1)
            }

            @Test
            func `errors that cannot be held against origin/main pass, and a line says why`() async throws {
                let error = "Core Tests.swift:1:2: note: [hand count] it did not compile at origin/main either: x"
                func passed(_ why: Swift.String) -> Counted { .init(notes: [error, "\(Self.subject): origin/main was not compiled, so they pass: \(why)"]) }
                let broken = try await Self.stage(swift: #"case "$*" in *--target*) echo out; echo err >&2; exit 1;; esac"#, swiftc: Self.error("x"))
                await Self.expect(passed("Core does not build there: err\nout\n"), in: broken)

                let bare = #"case "$*" in *-typecheck*hand-counts/base*) echo "a.swift:1:1: error: no such module 'B'" >&2; exit 1;; esac"#
                let missing = try await Self.stage(swiftc: bare + "\n" + Self.error("x"))
                await Self.expect(passed("no such module 'B'"), in: missing)
            }

            @Test
            func `a commit that Git cannot check out names the commit`() async throws {
                let stage = try await Self.stage(failing: "checkout")
                let checkout = Checkout(root: "\(stage.root)/core")
                let git = Git.Client(executable: "\(stage.root)/git")
                let head = try git.head(at: Fleet.Application.Compose.path(checkout.root))
                let error = #expect(throws: Fleet.Error.self) { _ = try checkout.base(at: head, git: git) }
                #expect(error.map { "\($0)".hasPrefix("cannot check out \("\(head)".prefix(12)): ") } == true)
            }

            @Test
            func `a clone of an earlier origin/main is made anew when it has not the commit`() async throws {
                let stage = try await Self.stage()
                let checkout = Checkout(root: "\(stage.root)/core")
                let git = Git.Client()
                let root = try Fleet.Application.Compose.path(checkout.root)
                _ = try checkout.base(at: git.head(at: root), git: git)
                let identity = ["-c", "user.name=a", "-c", "user.email=a@example.com", "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false"]
                let made = try await Fleet.Application.Sweep.Lint.run(["git", "-C", checkout.root] + identity + ["commit", "-q", "-a", "-m", "next"])
                #expect(made.code == 0, "\(made.err)")
                let next = try git.head(at: root)
                let base = try checkout.base(at: next, git: git)
                #expect(try git.head(at: Fleet.Application.Compose.path(base.root)) == next)
            }

            @Test
            func `a target that origin/main has not has no errors there`() async throws {
                let stage = try await Self.stage()
                let target = Checkout.Target(name: "New", settings: [], files: [], uses: [])
                #expect(try await Checkout(root: "\(stage.root)/core").compiled(target).isEmpty)
            }

            @Test
            func `a build is stale for a target whose file is newer, or whose folder lost one, and not by itself`() async throws {
                let stage = try await Self.stage()
                let checkout = Checkout(root: "\(stage.root)/core")
                let target = try #require(try checkout.targets(changed: ["Sources/Core/Core.swift"]).first)
                #expect(target.uses.map(\.target) == ["Core"])
                #expect(try checkout.targets(changed: ["Sources/Bare/Bare.swift", "Sources/CoreMore/A.swift"]).isEmpty)
                #expect(try checkout.targets(changed: ["Tests/Allocations/Core/A.swift"]).count == 1)
                func touch(_ time: Swift.String, _ files: Swift.String...) async throws {
                    let ran = try await Fleet.Application.Sweep.Lint.run(["touch", "-t", time] + files.map { "\(stage.root)/\($0)" })
                    #expect(ran.code == 0)
                }
                let deep = "Sources/Core/Deep/Gone.swift"
                try await touch("202601010000", "core/Sources/Core/Core.swift", "core/\(deep)", "built/Core.swiftmodule")
                func stale(_ deleted: [Swift.String] = []) throws -> [Swift.String] { try checkout.stale(target, in: "\(stage.root)/built", deleted: deleted) }
                #expect(try stale().isEmpty)
                try await touch("202601010001", "core/Sources/Core/Core.swift")
                #expect(try stale() == ["Core"])
                try await touch("202601010002", "built/Core.swiftmodule")
                Fleet.Application.Sweep.remove("\(checkout.root)/\(deep)")
                #expect(try stale().isEmpty)
                #expect(try stale(["Sources/Bare/A.swift"]).isEmpty)
                #expect(try stale([deep]) == ["Core"])
                #expect(try stale(["Sources/Core/Never/A.swift"]).isEmpty)
                let bare = Checkout.Target(name: "Bare", settings: [], files: [], uses: [(target: "Core", module: "Core", folder: "Sources/None")])
                #expect(try checkout.stale(bare, in: "\(stage.root)/built", deleted: []).isEmpty)
            }

            @Test
            func `an error of the compiler is read from a line that names a Swift file, and no other`() {
                func error(_ line: Swift.Substring) -> Checkout.Error? { .init(line, folder: "/r") }
                #expect(error("/r/A.swift:1:2: error: x") == .init(file: "A.swift", place: "1:2", message: "x"))
                #expect(error("/rest/A.swift:1:2: error: x")?.file == "/rest/A.swift")
                #expect(error("/r/A.swift:1:2: warning: x") == nil)
                #expect(error("/r/a.h:1:2: error: x") == nil)
                #expect(error(": error: x") == nil)
            }
        }
    }
#endif
