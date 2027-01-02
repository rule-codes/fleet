#if Command && os(Linux)
    import Cardinal
    import Tagged
    import Text
    import Fleet_Command_Test_Support
    import Test_Coverage
    import Test
    import Test_Mutation
    import File_System
    import Package_Manager
    import Package_Manager_Model
    import Fleet
    import Fleet_Reason
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Break.Narrowed Tests` {
        typealias Graph = Fleet.Application.Break.Graph
        typealias Narrowed = Fleet.Application.Break.Narrowed

        static let root = """
            // swift-tools-version: 6.2
            import PackageDescription
            let package = Package(
                name: "shapes",
                products: [
                    .library(name: "Shapes", targets: ["Shapes"]), .library(name: "Lines", targets: ["Lines", "Dots"]), .executable(name: "draw", targets: ["Draw"]),
                ],
                targets: [
                    .target(name: "Dots", path: "Code/Dots"), .target(name: "Lines", dependencies: ["Dots"]), .target(name: "Shapes", dependencies: [.target(name: "Lines")]),
                    .executableTarget(name: "Draw", dependencies: ["Shapes"]), .target(name: "Alone"),
                    .testTarget(name: "Lines Tests", dependencies: ["Lines"]), .testTarget(name: "Shapes Tests", dependencies: ["Lines", "Shapes"]),
                    .testTarget(name: "Draw Tests", dependencies: ["Draw", "Dots"]),
                ]
            )
            """

        static let nested = """
            // swift-tools-version: 6.2
            import PackageDescription
            let package = Package(
                name: "tests",
                dependencies: [.package(name: "shapes", path: "..")],
                targets: [
                    .target(name: "Support", dependencies: [.product(name: "Shapes", package: "shapes")]),
                    .testTarget(name: "Shapes Tests", dependencies: ["Support", .product(name: "Shapes", package: "shapes")]),
                    .testTarget(name: "Other Tests", dependencies: [.product(name: "Lines", package: "shapes")]),
                ]
            )
            """

        static func graph(_ manifest: Swift.String, at folder: Swift.String) throws -> Graph {
            for name in ["Code/Dots", "Sources/Lines", "Sources/Shapes", "Sources/Draw", "Sources/Alone", "Sources/Support"] { try Fleet.Application.Compose.make("\(folder)/\(name)") }
            try Fleet.Application.Compose.write(manifest, at: "\(folder)/Package.swift")
            return .init(try Package.Manager().evaluation(at: File.Directory(try Fleet.Application.Compose.path(folder))))
        }

        @Test(.hang)
        func `the package is cut to the targets, their tests and what those need`() throws {
            let folder = "/tmp/rule-break-narrowed-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(folder) }
            let root = try Self.graph(Self.root, at: folder)

            let lines = try Narrowed(to: ["Lines", "Lines"], root: root, nested: nil)
            #expect(lines.targets.map(\.path) == ["Sources/Lines"])
            #expect(lines.tests == ["Lines Tests"])
            #expect(lines.suites == ["."])
            let cut = try Self.graph(Self.root + (lines.cuts["."] ?? ""), at: folder)
            #expect(cut.targets.keys.sorted() == ["Dots", "Lines", "Lines Tests"])
            #expect(cut.products == ["Lines": ["Lines", "Dots"]])

            let dots = try Narrowed(to: ["Dots", "Draw"], root: root, nested: nil)
            #expect(dots.targets.map(\.path) == ["Code/Dots", "Sources/Draw"])
            #expect(dots.tests == ["Draw Tests"])

            let nested = try Self.graph(Self.nested, at: "\(folder)/Tests")
            let both = try Narrowed(to: ["Shapes"], root: root, nested: nested)
            #expect(both.suites == [".", "Tests"])
            #expect(both.tests == ["Shapes Tests"])
            #expect(try Self.graph(Self.nested + (both.cuts["Tests"] ?? ""), at: "\(folder)/Tests").targets.keys.sorted() == ["Shapes Tests", "Support"])
            let outer = try Narrowed(to: ["Dots"], root: root, nested: nested)
            #expect(outer.tests == ["Draw Tests", "Other Tests"])
            #expect(outer.cuts["."]?.contains("\"Lines\"") == true)
        }

        static let generating = """
            // swift-tools-version: 6.2
            import PackageDescription
            let package = Package(
                name: "made",
                products: [.library(name: "Made", targets: ["Made"])],
                targets: [.target(name: "Made", plugins: ["Maker"]), .plugin(name: "Maker", capability: .buildTool()), .testTarget(name: "Made Tests", dependencies: ["Made"])]
            )
            """

        static let beside = """
            // swift-tools-version: 6.2
            import PackageDescription
            let package = Package(
                name: "tests",
                dependencies: [.package(name: "made", path: "..")],
                targets: [
                    .executableTarget(name: "Probe"),
                    .testTarget(name: "Used Tests", dependencies: [.product(name: "Made", package: "made")]),
                ]
            )
            """

        @Test(.hang)
        func `the copy keeps the plugins of the package and the programs of the package of tests`() throws {
            let folder = "/tmp/rule-break-plugins-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(folder) }
            for name in ["Sources/Made", "Plugins/Maker", "Tests/Sources/Probe", "Tests/Tests/Used Tests"] { try Fleet.Application.Compose.make("\(folder)/\(name)") }
            let root = try Self.graph(Self.generating, at: folder)
            let nested = try Self.graph(Self.beside, at: "\(folder)/Tests")
            let part = try Narrowed(to: ["Made"], root: root, nested: nested)
            #expect(try Self.graph(Self.generating + (part.cuts["."] ?? ""), at: folder).targets.keys.sorted().contains("Maker"))
            #expect(try Self.graph(Self.beside + (part.cuts["Tests"] ?? ""), at: "\(folder)/Tests").targets.keys.sorted().contains("Probe"))
        }

        static let helped = """
            // swift-tools-version: 6.2
            import PackageDescription
            let package = Package(
                name: "locks",
                targets: [
                    .target(name: "Lock"), .target(name: "File"), .executableTarget(name: "Tool", path: "Sources/Tool"),
                    .executableTarget(name: "Lock Helper", dependencies: ["File"], path: "Tests/Support/Lock Helper"),
                    .testTarget(name: "Lock Tests", dependencies: ["Lock"]),
                ]
            )
            """

        @Test(.hang)
        func `the copy keeps a program under Tests that a test may start, and what it needs`() throws {
            let folder = "/tmp/rule-break-helper-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(folder) }
            for name in ["Sources/Lock", "Sources/File", "Sources/Tool", "Tests/Support/Lock Helper"] { try Fleet.Application.Compose.make("\(folder)/\(name)") }
            let part = try Narrowed(to: ["Lock"], root: try Self.graph(Self.helped, at: folder), nested: nil)
            #expect(part.targets.map(\.target) == ["Lock"])
            let cut = try Self.graph(Self.helped + (part.cuts["."] ?? ""), at: folder)
            #expect(cut.targets.keys.sorted() == ["File", "Lock", "Lock Helper", "Lock Tests"])
        }

        @Test(.hang)
        func `a target without code to break, or without a test, is refused by its name`() throws {
            let folder = "/tmp/rule-break-refused-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(folder) }
            let root = try Self.graph(Self.root, at: folder)
            for (name, said) in [
                ("Gone", "the package has no target Gone whose code can be broken; it has Alone, Dots, Draw, Lines, Shapes"),
                ("Lines Tests", "the package has no target Lines Tests whose code can be broken"),
                ("Alone", "no test target of the package depends on Alone"),
            ] {
                let error = #expect(throws: Fleet::Fleet.Error.self) { try Narrowed(to: [name], root: root, nested: nil) }
                #expect(error.map { "\($0)" }?.contains(said) == true, "\(name)")
            }
        }

        @Test func `a build that was killed is named with its signal, and never as a failing test`() {
            typealias Ending = Fleet.Application.Break.Ending
            #expect(Ending(code: 137, output: "[5 / 9] Kit").said == "the build was killed by signal 9 (SIGKILL), which Linux sends when no memory is left")
            #expect(Ending(code: 143, output: "").said == "the build was killed by signal 15 (SIGTERM)")
            #expect(Ending(code: 139, output: "◇ Test run started.").said == "swift test was killed by signal 11 while the tests ran")
            #expect(Ending(code: 134, output: "Test Suite 'All tests' started").said == "swift test was killed by signal 6 while the tests ran")
            #expect(Ending(code: 1, output: "error: a.swift\nerror: Build failed\n").said == "the package does not build")
            #expect([1, 128, 193].map { Ending(code: $0, output: "").said } == ["the tests fail", "the tests fail", "the tests fail"])
        }

        static let stacked = """
            // swift-tools-version: 6.4
            import PackageDescription

            let package = Package(
                name: "kit",
                products: [.library(name: "Low", targets: ["Low"]), .library(name: "High", targets: ["High"])],
                targets: [
                    .target(name: "Low"), .target(name: "High", dependencies: ["Low"]),
                    .testTarget(name: "Low Tests", dependencies: ["Low"]), .testTarget(name: "High Tests", dependencies: ["High"]),
                ]
            )

            """

        static let before = """
            public func low(_ value: Int) -> Int {
                if value > 0 {
                    return 1
                }
                return 2
            }

            """

        static let after = """
            public func other(_ value: Int) -> Int {
                value > 5 ? value : 0
            }

            public func low(_ value: Int) -> Int {
                if value > 0 {
                    return other(value) + 1
                }
                if value < -10 {
                    return 3
                }
                return 2
            }

            """

        static func unrun(_ target: Swift.String, in root: Swift.String, build: Swift.String) async throws -> [Swift.String] {
            let trial = try await Fleet.Application.Break.Trial(root: root, build: build, bodies: false).narrowed(to: [target])
            return trial.unrun(try await trial.regions()).found.map { stretch in
                "\(stretch.region.file):\(stretch.region.start.line):\(stretch.region.start.column) \(stretch.text)"
            }
        }

        @Test(.hang)
        func `the list of a target does not change with what another target left in the build folder`() async throws {
            let scene = try Scene()
            defer { scene.remove() }
            try scene.write(Self.stacked, at: "kit/Package.swift")
            try scene.write(Self.before, at: "kit/Sources/Low/Low.swift")
            try scene.write("import Low\n\npublic func high() -> Int { low(1) }\n", at: "kit/Sources/High/High.swift")
            try scene.write("import Low\nimport Testing\n\n@Test func one() { #expect(low(1) > 0) }\n", at: "kit/Tests/Low Tests/Low.swift")
            try scene.write("import High\nimport Testing\n\n@Test func two() { #expect(high() > 0) }\n", at: "kit/Tests/High Tests/High.swift")
            let root = "\(scene.root)/kit"
            _ = try await Self.unrun("High", in: root, build: "\(scene.root)/used")
            try scene.write(Self.after, at: "kit/Sources/Low/Low.swift")
            let used = try await Self.unrun("Low", in: root, build: "\(scene.root)/used")
            let empty = try await Self.unrun("Low", in: root, build: "\(scene.root)/empty")
            #expect(!empty.isEmpty)
            #expect(used == empty)
        }
    }
#endif
