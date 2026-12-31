#if Command && os(Linux)
    import Source
    import Source_Swift
    import File_System
    import Fleet
    import Fleet_Counted
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.hang)
    struct `Fleet.Application.Allocations.tested Tests` {
        typealias Scene = Fleet.Application.Allocations.Scene
        typealias Counted = `Fleet.Application.Allocations+counted Tests`

        static let files = [
            "Package.swift": """
            // swift-tools-version: 6.4
            import PackageDescription

            let package = Package(
                name: "kit",
                products: [.library(name: "Kit", targets: ["Kit"]), .library(name: "Kit Macros", targets: ["Kit Macros"])],
                traits: [.trait(name: "Macros")],
                targets: [.target(name: "Kit"), .target(name: "Kit Macros"), .testTarget(name: "Kit Tests", dependencies: ["Kit", "Kit Macros"])]
            )

            """,
            "Sources/Kit/Kit.swift": "public enum Kit {\n    public static func size() -> Int { 0 }\n}\n",
            "Sources/Kit Macros/Kit.Macro.swift": "public enum Made {\n    public static func size() -> Int { 0 }\n}\n",
            "Tests/Kit Tests/Models/Model.swift": "#if Macros\nimport Kit_Macros\nenum Model { static let place = #filePath }\n#endif\n",
            "Tests/Kit Tests/Kit Tests.swift": "import Testing\n@Test func runs() {}\n",
            "Tests/Allocations/Kit Tests/Allocations+Model Tests.swift":
                "extension Allocations { @Test func reads() { Self.record(\"reading a model\", expected: 3) { _ = Model.place } } }\n",
        ]

        static func scene(printing lines: [Swift.String]) async throws -> Scene {
            let scene = try await Scene(Self.files)
            let tests = try scene.tests()
            let own = [
                Scene.counted(try #require(tests["Kit.size()"]), 0),
                Scene.counted(try #require(tests["Made.size()"]), 0).replacing("\tKit'", with: "\tKit_Macros'"),
            ]
            try scene.answer(["test": (own + lines.map { $0.replacing("\tKit'", with: "\tKit_Tests'") }).joined(separator: "\n")])
            try await scene.stand(in: "valgrind", "#!/bin/bash\nexit 1\n")
            return scene
        }

        @Test
        func `a call beside a test target's own models is counted against its ceiling`() async throws {
            for (count, code, state) in [(3, 0, "held"), (2, 0, "held"), (4, 1, "over")] as [(Swift.Int, Swift.Int32, Swift.String)] {
                let scene = try await Self.scene(printing: [Scene.counted("reading a model", count, expected: 3)])
                defer { scene.remove() }
                let lines = try await Counted.run(.init(), in: scene, exits: code).lines
                #expect(lines.contains("    \(state)\treading a model\t\(count)\t3"), "\(lines)")
                #expect(lines.contains("Kit Tests: 1 calls counted (1 by hand), 0 public declarations not counted, 0 not on this platform"))
            }
        }

        @Test
        func `the models are compiled at their own place with each trait and product, and the files with tests are left out`() async throws {
            let scene = try await Self.scene(printing: [Scene.counted("reading a model", 3, expected: 3)])
            defer { scene.remove() }
            _ = try await Counted.run(.init(), in: scene, exits: 0)
            let scratch = "\(scene.checkout)/.build/allocations"
            let own = try Fleet.Application.Allocations.swiftFiles(under: "\(scratch)/Tests/Kit Tests Allocations").map(Fleet.Application.Allocations.basename)
            #expect(own.sorted() == ["Kit Tests Allocations.swift", "Own Models Model.swift", "Written Allocations+Model Tests.swift"])
            let model = try #require(Fleet.CI.Command.text(atPath: "\(scratch)/Tests/Kit Tests Allocations/Own/Models/Own Models Model.swift"))
            #expect(model.hasPrefix("#sourceLocation(file: \"\(scene.checkout)/Tests/Kit Tests/Models/Model.swift\", line: 1)\n#if Macros\n"))
            let suite = try #require(Fleet.CI.Command.text(atPath: "\(scratch)/Tests/Kit Tests Allocations/Kit Tests Allocations.swift"))
            #expect(!suite.contains("import Kit"))
            let manifest = try #require(Fleet.CI.Command.text(atPath: "\(scratch)/Package.swift"))
            let target = try #require(manifest.split(separator: ".testTarget(").first { $0.contains("name: \"Kit Tests Allocations\"") })
            #expect(target.contains(".define(\"Macros\")") && target.contains(".product(name: \"Kit Macros\""))
        }

        @Test
        func `a counted call of a test target that prints no count makes the package red by its name`() async throws {
            let scene = try await Self.scene(printing: [])
            defer { scene.remove() }
            let (lines, said) = try await Counted.run(.init(), in: scene, exits: 1)
            #expect(lines.last?.hasPrefix("red: ") == true, "\(lines)")
            #expect(said.contains("the hand-written counted call for reading a model printed no count"))
        }

        @Test
        func `a path is written so that Swift reads it back`() {
            let path = File.Path(#"/a "b"\c.swift"#)
            #expect(Fleet::Fleet.Counted.Scratch.own("let a = 1\n", from: path) == #"#sourceLocation(file: "/a \"b\"\\c.swift", line: 1)"# + "\nlet a = 1\n")
            #expect(Fleet::Fleet.Counted.Scratch.own("Models/Model.swift") == "Own/Models/Own Models Model.swift")
        }
    }
#endif
