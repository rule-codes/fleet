#if Command && !os(Windows)
    import Test
    import Test_Apple_Stream
    import File_System
    import Git
    import Git_Client
    import Process
    import Fleet
    import Fleet_Limits
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Test.Unrun Tests` {
        static let manifest = """
            // swift-tools-version: 6.2
            import PackageDescription
            let package = Package(name: "kit", traits: ["Extra"], targets: [.testTarget(name: "Kit Tests")])
            """

        static let kit = """
            import Testing
            @Test func runs() {}
            @Test(.enabled(if: false, "only when optimized")) func conditional() {}
            #if Extra
                @Test func traited() {}
            #endif
            #if NEVER
                @Test
                func never() {}
            #endif
            @Suite(.disabled("no database")) struct Store {
                @Test func reads() {}
            }
            """

        static let left = """
            import Testing
            @Test func outside() {}
            """

        static let counted = """
            import Testing
            extension Allocations { @Test func counts() {} }
            """

        static func git(_ arguments: [Swift.String], at directory: Swift.String) throws {
            let output = try Process.Spawn.run(
                .init(
                    executable: Git.Client.installed,
                    arguments: ["-c", "user.name=Rule Tests", "-c", "user.email=tests@example.com"] + arguments,
                    stdout: .pipe,
                    stderr: .pipe,
                    directory: File.Path(directory)
                )
            )
            #expect(output.status == .exited(code: 0), "git \(arguments)")
        }

        @Test(.timeLimit(.minutes(5)))
        func `a changed file's tests that did not run are named, and each skipped one with its comment`() async throws {
            let made = "/tmp/rule-test-unrun-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(made) }
            for directory in ["Tests/Kit Tests", "Tests/Left", "Tests/Allocations/Kit"] { try Fleet.Application.Compose.make("\(made)/\(directory)") }
            let root = "\(try Fleet.Application.Rename.resolved(made))"
            try Fleet.Application.Compose.write(Self.manifest, at: "\(root)/Package.swift")
            try Self.git(["init", "--quiet"], at: root)
            try Self.git(["add", "Package.swift"], at: root)
            try Self.git(["commit", "--quiet", "--message", "package"], at: root)
            try Self.git(["update-ref", "refs/remotes/origin/main", "HEAD"], at: root)
            try Fleet.Application.Compose.write("let plain = 1\n", at: "\(root)/Plain.swift")
            try Fleet.Application.Compose.write(Self.kit, at: "\(root)/Tests/Kit Tests/Kit Tests.swift")
            try Fleet.Application.Compose.write(Self.left, at: "\(root)/Tests/Left/Left Tests.swift")
            try Fleet.Application.Compose.write(Self.counted, at: "\(root)/Tests/Allocations/Kit/Counted Tests.swift")
            let built = try await Fleet.Application.Sweep.Lint.run(
                ["swift", "build", "--build-tests", "-c", "release", "-Xswiftc", "-enable-testing", "--package-path", root]
            )
            try #require(built.code == 0, "\(built.out)\(built.err)")
            let run = try await Fleet.Application.Test.Run.tests(["test", "-c", "release", "-Xswiftc", "-enable-testing", "--skip-build"], in: root)
            try #require(run.code == 0, "\(run.log)")
            var contained: Swift.Set<Test::Test.Apple.Stream.Place> = []
            var skipped: [Test::Test.Apple.Stream.Place: Swift.String] = [:]
            for program in run.programs {
                contained.formUnion(program.stream.contained)
                skipped.merge(program.stream.skipped) { first, _ in first }
            }

            let unrun = Fleet.Application.Test.Unrun(
                of: try Fleet.Application.Test.Unrun.declared(at: root),
                contained: contained,
                skipped: skipped,
                holds: try Fleet.Application.Test.Unrun.holding(at: root)
            )

            #expect(unrun.counted.map(\.name) == ["counts"])
            #expect(unrun.absent.map(\.name) == ["traited", "never", "outside"])
            #expect(unrun.skipped.map(\.test.name) == ["conditional", "reads"])
            #expect(unrun.skipped.map(\.comment) == ["only when optimized", "no database"])
            #expect(unrun.fails(forked: false))
            #expect(!unrun.fails(forked: true))
            #expect(unrun.lines(forked: true).filter { $0.hasSuffix("in a fork it is only named") }.count == 3)
            #expect(unrun.lines(forked: false).contains("skipped: conditional (Tests/Kit Tests/Kit Tests.swift:3): only when optimized"))
        }

        @Test func `a skipped test alone fails nothing`() {
            let place = Test::Test.Apple.Stream.Place(source: "Tests/A Tests/A.swift", line: 1)
            let unrun = Fleet.Application.Test.Unrun(of: [.init(name: "a", place: place)], contained: [place], skipped: [place: ""]) { _ in true }
            #expect(!unrun.fails(forked: false))
            #expect(unrun.lines(forked: false) == ["skipped: a (Tests/A Tests/A.swift:1): its condition has no comment"])
        }

        @Test func `a counted file that no target holds is named and fails nothing`() {
            let place = Test::Test.Apple.Stream.Place(source: "Tests/Allocations/Kit/A.swift", line: 2)
            let unrun = Fleet.Application.Test.Unrun(of: [.init(name: "a", place: place)], contained: [], skipped: [:]) { _ in false }
            #expect(!unrun.fails(forked: false))
            #expect(unrun.lines(forked: false).first?.hasSuffix("rule codes allocations --count judges it") == true)
            let held = Fleet.Application.Test.Unrun(of: [.init(name: "a", place: place)], contained: [], skipped: [:]) { _ in true }
            #expect(held.fails(forked: false))
        }

        @Test(.hang)
        func `a target of the manifest holds the files under its path, less what it leaves out`() throws {
            let made = "/tmp/rule-test-holds-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(made) }
            try Fleet.Application.Compose.make(made)
            try Fleet.Application.Compose.write(
                """
                // swift-tools-version: 6.2
                import PackageDescription
                let package = Package(name: "kit", targets: [.testTarget(name: "Held", path: "Tests/Allocations/Held", exclude: ["Out"]), .target(name: "Kit")])
                """,
                at: "\(made)/Package.swift"
            )
            let holds = try Fleet.Application.Test.Unrun.holding(at: made)
            #expect(holds("Tests/Allocations/Held/A.swift"))
            #expect(!holds("Tests/Allocations/Held/Out/A.swift"))
            #expect(!holds("Tests/Allocations/Other/A.swift"))
            #expect(!holds("Sources/Kit/A.swift"))
        }

        @Test func `a part of the tests and the measuring of limits are not judged`() {
            #expect(Fleet.Application.Test.Unrun.judges(part: "", limits: false))
            #expect(!Fleet.Application.Test.Unrun.judges(part: "2/3", limits: false))
            #expect(!Fleet.Application.Test.Unrun.judges(part: "", limits: true))
        }

        @Test func `the second package of tests states its places from its own folder`() {
            let place = Test::Test.Apple.Stream.Place(source: "A Tests/A.swift", line: 4)
            #expect(Fleet.Application.Test.Unrun.placed(place, from: "Tests") == .init(source: "Tests/A Tests/A.swift", line: 4))
            #expect(Fleet.Application.Test.Unrun.placed(place, from: ".") == place)
        }

        @Test func `the files of another nested package and of fixtures are not read`() {
            let packages: Swift.Set<Swift.String> = ["Tests", "Leaf"]
            func isRead(_ file: Swift.String) -> Swift.Bool { Fleet.Application.Test.Unrun.isRead(file, isPackage: packages.contains) }
            #expect(isRead("Tests/A Tests/A.swift"))
            #expect(!isRead("Leaf/Tests/A Tests/A.swift"))
            #expect(!isRead("Tests/Fixtures/kit/A.swift"))
        }
    }
#endif

#if Command && !os(Windows)
    extension `Fleet.Application.Test.Unrun Tests` {
        @Test(.hang)
        func `a manifest SwiftPM cannot read is named with its folder`() throws {
            let made = "/tmp/rule-test-broken-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(made) }
            try Fleet.Application.Compose.make(made)
            try Fleet.Application.Compose.write("// swift-tools-version: 6.2\nnot a manifest\n", at: "\(made)/Package.swift")
            let error = #expect(throws: Fleet.Error.self) { _ = try Fleet.Application.Test.Unrun.holding(at: made) }
            #expect(error.map { "\($0)".contains("SwiftPM cannot read the manifest of \(made)/") } == true)
        }
    }
#endif
