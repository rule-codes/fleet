#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import Git_Client
    import Process
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Lint.Counted Tests` {
        typealias Files = Fleet.Application.Lint.Comparison.Fixture

        struct Fixture {
            static let folder = "Tests/Allocations/Core"
            static let source = "public enum Core {\n    public static func one() -> Int { 1 }\n}\n"

            let root: File.Directory
            let checkout: File.Path

            static func source(shim: Swift.Bool) -> Swift.String {
                shim ? "public import Core_Shims\n" + source : source
            }

            static let gated = "#if Extra\n    extension Core {\n        public static func two() -> Int { 2 }\n    }\n#endif\n"

            init(hand call: Swift.String, shim: Swift.Bool = false, trait: Swift.Bool = false) throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-hand-counts-tests", key: "", suffix: "")
                root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-hand-counts-tests-"))
                let upstream = File.Path("\(root.path)/upstream")
                checkout = File.Path("\(root.path)/checkout")
                try Git.Client().initialize(at: upstream, worktree: .created)
                try Files.run(["symbolic-ref", "HEAD", "refs/heads/main"], at: upstream)
                try File.Directory(File.Path("\(upstream)/Sources/Core")).create.recursive()
                try File.Directory(File.Path("\(upstream)/\(Self.folder)")).create.recursive()
                if shim {
                    let shims = "Sources/Core Shims"
                    try File.Directory(File.Path("\(upstream)/\(shims)/include")).create.recursive()
                    try Files.write("static inline int core_one(void) { return 1; }\n", to: "\(shims)/include/core_shims.h", in: upstream)
                    try Files.write("#include \"core_shims.h\"\n", to: "\(shims)/core_shims.c", in: upstream)
                }
                let dependency = shim ? "dependencies: [\"Core Shims\"], " : ""
                let shimmed = shim ? ", .target(name: \"Core Shims\", path: \"Sources/Core Shims\")" : ""
                let traits = trait ? "traits: [.trait(name: \"Extra\")], " : ""
                let manifest = """
                    // swift-tools-version: 6.2
                    import PackageDescription
                    let package = Package(
                        name: "core",
                        products: [.library(name: "Core", targets: ["Core"])],
                        \(traits)
                        targets: [.target(name: "Core", \(dependency)swiftSettings: [.enableUpcomingFeature("ExistentialAny")])\(shimmed)]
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
                try Files.write(Self.source(shim: shim) + (trait ? Self.gated : ""), to: "Sources/Core/Core.swift", in: upstream)
                try Files.write(hand, to: "\(Self.folder)/Core Allocations Tests.swift", in: upstream)
                try Files.commit("start", at: upstream)
                try Files.run(["clone", "--quiet", "\(upstream)", "\(checkout)"], at: File.Path("\(root.path)"))
            }

            func build() throws {
                let output = try Fleet.Application.spawn(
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

        @Test func `a count over a package with a C target compiles, and a broken one is an error`() async throws {
            let fixture = try Fixture(hand: "Core.one()", shim: true)
            defer { try? fixture.root.delete.recursive() }
            try Files.write(Fixture.source(shim: true) + "public enum More {}\n", to: "Sources/Core/Core.swift", in: fixture.checkout)
            try fixture.build()
            #expect(await fixture.measure() == .init())

            try Files.write(Fixture.source(shim: true).replacing("one()", with: "first()"), to: "Sources/Core/Core.swift", in: fixture.checkout)
            try fixture.build()
            let broken = await fixture.measure()
            #expect(broken.notes.isEmpty)
            #expect(broken.failing.count == 1)
            #expect(broken.failing.first?.contains("has no member 'one'") == true)
        }

        @Test func `a count of what a trait adds compiles though the build left the trait off`() async throws {
            let fixture = try Fixture(hand: "Core.two()", trait: true)
            defer { try? fixture.root.delete.recursive() }
            try Files.write(Fixture.source + Fixture.gated + "public enum More {}\n", to: "Sources/Core/Core.swift", in: fixture.checkout)
            try fixture.build()
            #expect(await fixture.measure() == .init())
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
