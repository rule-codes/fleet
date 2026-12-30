#if Command
    import File_System
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Fork.Oracle.lay Tests` {
        @Test func `the upstream's test data is laid into each test bundle, and its sources are not`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("{}", to: "Tests/Tes/Tests.json")
            try stage.write("", to: "Tests/ATests/One.swift")
            try stage.write("", to: "Tests/Info-macOS.plist")
            try stage.write("", to: "Tests/ATests/.hidden")
            try stage.write("", to: ".build/out/Products/Debug/ATests.xctest/Contents/MacOS/ATests")
            try stage.write("kept", to: ".build/out/Products/Debug/BTests.xctest/Contents/Resources/Tests.json")
            try stage.write("", to: ".build/out/Products/Debug/BTests.xctest/Contents/MacOS/BTests")
            try Fleet.Application.Fork.Oracle.lay(fixtures: stage.root)
            #expect(try stage.text(".build/out/Products/Debug/ATests.xctest/Contents/Resources/Tests.json") == "{}")
            #expect(try stage.text(".build/out/Products/Debug/BTests.xctest/Contents/Resources/Tests.json") == "kept")
            #expect(try !stage.exists(".build/out/Products/Debug/ATests.xctest/Contents/Resources/One.swift"))
            #expect(try !stage.exists(".build/out/Products/Debug/ATests.xctest/Contents/Resources/Info-macOS.plist"))
            #expect(try !stage.exists(".build/out/Products/Debug/ATests.xctest/Contents/Resources/.hidden"))
        }

        @Test func `test data that the fork's package holds as a link is laid as a file`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("{}", to: "upstream/Tests/Tes/Tests.json")
            try stage.write("", to: "upstream/Tests/ATests/One.swift")
            try stage.write("[]", to: "upstream/Tests/ATests/Data/Own.json")
            try stage.write("", to: "package/.build/out/Products/Debug/ATests.xctest/Contents/MacOS/ATests")
            _ = try Fleet.Application.Fork.Oracle.lay(
                tests: "\(stage.root)/upstream/Tests",
                beside: [],
                of: "\(stage.root)/fork",
                into: "\(stage.root)/package/Tests"
            )
            try Fleet.Application.Fork.Oracle.lay(fixtures: "\(stage.root)/package")
            let resources = "package/.build/out/Products/Debug/ATests.xctest/Contents/Resources"
            for (name, text) in [("Tests.json", "{}"), ("Own.json", "[]")] {
                #expect(try stage.text("\(resources)/\(name)") == text)
                #expect(!File(try Fleet.Application.Compose.path("\(stage.root)/\(resources)/\(name)")).stat.isSymlink)
            }
        }

        @Test func `a package without test data or without bundles is left as it is`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("", to: "Tests/ATests/One.swift")
            try Fleet.Application.Fork.Oracle.lay(fixtures: stage.root)
            try stage.write("{}", to: "Tests/ATests/data.json")
            try Fleet.Application.Fork.Oracle.lay(fixtures: stage.root)
            #expect(try !stage.exists(".build"))
        }
    }
#endif
