#if Command
    import File_System
    import Git
    import Git_Client
    import Process
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Lint.Counted Tests` {
        typealias Files = Fleet.Application.Lint.Comparison.Test.Fixture

        struct Fixture {
            static let folder = "Tests/Allocations/Core"
            static let source = "public enum Core {\n    public static func one() -> Int { 1 }\n}\n"

            let root: File.Directory
            let checkout: File.Path

            init(hand call: Swift.String) throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-hand-counts-tests", key: "", suffix: "")
                root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-hand-counts-tests-"))
                let upstream = File.Path("\(root.path)/upstream")
                checkout = File.Path("\(root.path)/checkout")
                try Git.Client().initialize(at: upstream, worktree: .created)
                try Files.run(["symbolic-ref", "HEAD", "refs/heads/main"], at: upstream)
                try File.Directory(File.Path("\(upstream)/Sources/Core")).create.recursive()
                try File.Directory(File.Path("\(upstream)/\(Self.folder)")).create.recursive()
                let manifest = """
                    // swift-tools-version: 6.2
                    import PackageDescription
                    let package = Package(
                        name: "core",
                        products: [.library(name: "Core", targets: ["Core"])],
                        targets: [.target(name: "Core", swiftSettings: [.enableUpcomingFeature("ExistentialAny")])]
                    )

                    """
                let hand = """
                    #if (os(macOS) || os(Linux)) && !DEBUG
                        import Benchmark
                        import Core
                        import Testing

                        extension Allocations {
                            @Test func `one is counted`() {
                                Self.record("Core.one()", expected: 0) { Benchmark.consume(\(call)) }
                            }
                        }
                    #endif

                    """
                try Files.write(manifest, to: "Package.swift", in: upstream)
                try Files.write(".build/\n", to: ".gitignore", in: upstream)
                try Files.write(Self.source, to: "Sources/Core/Core.swift", in: upstream)
                try Files.write(hand, to: "\(Self.folder)/Core Allocations Tests.swift", in: upstream)
                try Files.commit("start", at: upstream)
                try Files.run(["clone", "--quiet", "\(upstream)", "\(checkout)"], at: File.Path("\(root.path)"))
            }

            func build() throws {
                let output = try Process.Spawn.run(
                    .init(executable: "/usr/bin/env", arguments: ["swift", "build"], stdout: .pipe, stderr: .pipe, directory: checkout)
                )
                #expect(output.status == .exited(code: 0), "\(Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self))")
            }

            func measure() async -> Fleet.Application.Lint.Counted {
                await Fleet.Application.Lint.Counted.measure(at: checkout, git: Git.Client())
            }
        }

        @Test func `a change that breaks a hand-written count is an error, and one that keeps it is nothing`() async throws {
            let fixture = try Fixture(hand: "Core.one()")
            defer { try? fixture.root.delete.recursive() }
            #expect(await fixture.measure() == .init())

            try Files.write(Fixture.source + "public enum More {}\n", to: "Sources/Core/Core.swift", in: fixture.checkout)
            let unbuilt = await fixture.measure()
            #expect(unbuilt.failing.isEmpty)
            #expect(unbuilt.notes.first?.contains("run swift build and lint again") == true)
            try fixture.build()
            #expect(await fixture.measure() == .init())

            try Files.write(Fixture.source.replacing("one()", with: "first()"), to: "Sources/Core/Core.swift", in: fixture.checkout)
            try fixture.build()
            let broken = await fixture.measure()
            #expect(broken.notes.isEmpty)
            #expect(broken.failing.count == 1)
            #expect(broken.failing.first?.hasPrefix("\(Fixture.folder)/Core Allocations Tests.swift:8:") == true)
            #expect(broken.failing.first?.contains("error: [hand count]") == true)
            #expect(broken.failing.first?.contains("has no member 'one'") == true)
        }

        @Test func `a change to a package whose count was broken before is a note`() async throws {
            let fixture = try Fixture(hand: "Core.zero()")
            defer { try? fixture.root.delete.recursive() }
            try Files.write(Fixture.source + "public enum More {}\n", to: "Sources/Core/Core.swift", in: fixture.checkout)
            try fixture.build()
            let counted = await fixture.measure()
            #expect(counted.failing.isEmpty)
            #expect(counted.notes.count == 1)
            #expect(counted.notes.first?.contains("did not compile at origin/main either") == true)
        }
    }
#endif
