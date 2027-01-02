#if Command && (os(Linux) || os(macOS))
    import Fleet_Command_Test_Support
    import Test
    import Test_Coverage
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension `Fleet.Application.Coverage Tests` {
        @Suite struct Counts {}
    }

    extension `Fleet.Application.Coverage Tests`.Counts {
        static let manifest = """
            // swift-tools-version: 6.2
            import PackageDescription
            let package = Package(
                name: "kit",
                products: [.library(name: "Kit", targets: ["Kit"])],
                targets: [.target(name: "Kit"), .testTarget(name: "Kit Tests", dependencies: ["Kit"])]
            )

            """

        static let source = """
            #if canImport(Glibc)
            import Glibc
            #else
            import Darwin
            #endif
            public func once(_ n: Int) -> Int {
                if n != 7 { return 1 } else { return 2 }
            }
            struct Odd: Error {}
            func odd(_ n: Int) throws -> Int { if n != 7 { throw Odd() }; return n }
            public func thrown(_ n: Int) throws -> Int {
                let read = try odd(n)
                return read + 3
            }
            public func ends(_ n: Int?) -> Int {
                guard let n else { _exit(70) }
                return n
            }
            public func pack<each T: Equatable>(_ x: repeat each T) -> Bool {
                for y in repeat each x {
                    if y != y { return false }
                }
                return true
            }

            """

        static let tests = """
            import Dispatch
            import Kit
            import Testing
            @Test func counts() {
                DispatchQueue.concurrentPerform(iterations: 8) { thread in
                    for i in 0..<200_000 {
                        let n = thread == 3 && i == 5 ? 7 : 1
                        _ = once(n)
                        _ = try? thrown(n)
                    }
                }
            }
            @Test func ending() async { await #expect(processExitsWith: .exitCode(70)) { _ = ends(nil) } }
            @Test func packs() { #expect(pack(1, "a") && ends(1) == 1) }

            """

        @Test(.hang) func `the compiler's errors are shown when a test does not compile`() async throws {
            let stage = try Fleet.Application.Stage()
            let folder = "\(stage.root)/kit"
            try stage.write(Self.manifest, to: "kit/Package.swift")
            try stage.write("public func once() -> Int { 1 }\n", to: "kit/Sources/Kit/Kit.swift")
            try stage.write("import Testing\n@Test func counts() { #expect(once() == 1) }\n", to: "kit/Tests/Kit Tests/Kit Tests.swift")
            let read = try await Fleet.Application.Coverage.exports(manifest: Self.manifest, root: folder, build: ".build")
            #expect(read.failed != 0)
            let shown = Fleet.Application.Coverage.failures(read.output)
            #expect(shown.contains { $0.contains("Kit Tests.swift:2:") && $0.contains("error: cannot find 'once' in scope") }, "\(shown)")
        }

        @Test(.hang) func `a build that a test starts itself is given the package's mirrors`() async throws {
            let stage = try Fleet.Application.Stage()
            let folder = "\(stage.root)/kit"
            try stage.write(Self.manifest, to: "kit/Package.swift")
            try stage.write(#"{"object":[],"version":1}"#, to: "kit/.swiftpm/configuration/mirrors.json")
            try stage.write("public func once() -> Int { 1 }\n", to: "kit/Sources/Kit/Kit.swift")
            try stage.write(
                """
                #if canImport(Glibc)
                import Glibc
                #else
                import Darwin
                #endif
                import Testing
                @Test func named() throws {
                    let mirrors = String(cString: try #require(getenv("SWIFTPM_MIRROR_CONFIG")))
                    #expect(mirrors.hasSuffix("/kit/.swiftpm/configuration/mirrors.json"))
                }

                """,
                to: "kit/Tests/Kit Tests/Kit Tests.swift"
            )
            let read = try await Fleet.Application.Coverage.exports(manifest: Self.manifest, root: folder, build: ".build")
            #expect(read.failed == 0, "\(read.output)")
        }

        @Test(.hang) func `what many threads, an exit without handlers and a loop over a pack ran is counted, and a branch no test ran is not`() async throws {
            let stage = try Fleet.Application.Stage()
            let folder = "\(stage.root)/kit"
            try stage.write(Self.manifest, to: "kit/Package.swift")
            try stage.write(Self.source, to: "kit/Sources/Kit/Kit.swift")
            try stage.write(Self.tests, to: "kit/Tests/Kit Tests/Kit Tests.swift")
            let read = try await Fleet.Application.Coverage.exports(manifest: Self.manifest, root: folder, build: ".build")
            #expect(read.failed == 0, "\(read.output)")
            let regions = Test::Test.Coverage.Export(read.exports).regions(
                root: folder,
                libraries: [(target: "Kit", directory: "\(folder)/Sources/Kit")],
                uncounted: ["Sources/Kit/Kit.swift": .init(source: Self.source)]
            )
            let counts = Swift.Dictionary(regions.map { ($0.text(in: Self.source), $0.count) }, uniquingKeysWith: Swift.max)
            #expect(counts["{ return 1 }"] == 1_599_999)
            #expect(counts["{ return 2 }"] == 1)
            #expect(counts["return read + 3"] == 1)
            #expect(counts["{ if y != y { return false } }"] == 1)
            #expect(counts["{ return false }"] == 0)
            #if os(Linux)
                #expect(counts["{ _exit(70) }"] == 1)
            #endif
        }
    }
#endif
