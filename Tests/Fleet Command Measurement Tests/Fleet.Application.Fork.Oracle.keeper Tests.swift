#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import File_System
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Fork.Oracle.keeper Tests` {
        typealias Judged = Fleet.Application.Stage.Judged

        typealias Oracle = Fleet.Application.Fork.Oracle

        @Test
        func `the files of a folder are named from the checkout, in order, without the one the oracle adds`() throws {
            let stage = try Fleet.Application.Stage()
            for file in ["Tests/b.swift", "Tests/A/a.txt", "Tests/A/\(Oracle.keeper)", "Other/c.swift"] { try stage.write("", to: "\(file)") }
            #expect(try Oracle.files(of: "Tests", in: stage.root) == ["Tests/A/a.txt", "Tests/b.swift"])
            #expect(try Oracle.files(of: "Gone", in: stage.root).isEmpty)
            #expect(try Oracle.files(of: "Tests/b.swift", in: stage.root).isEmpty)
        }

        @Test
        func `two files that are no text are said to differ, and a file Git cannot be asked about is an error`() async throws {
            let stage = try Fleet.Application.Stage()
            for (side, text) in [("a", "\u{0}1"), ("b", "\u{0}2")] { try stage.write(text, to: "\(side)/x") }
            #expect(try await Oracle.difference(of: "x", from: "\(stage.root)/a", to: "\(stage.root)/b") == ["the two are not the same, and are no text"])
            let long = Swift.String(repeating: "x", count: 2_000_000)
            let error = await #expect(throws: Fleet.Error.self) { try await Oracle.difference(of: long, from: stage.root, to: stage.root) }
            #expect(error.map { "\($0)".hasPrefix("cannot run git diff on \(long): ") } == true)
        }

        @Test
        func `an error of Git is thrown with what it said`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.tool("git", "echo broken >&2; exit 128")
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(root)
                    let error = await #expect(throws: Fleet.Error.self) { try await Fleet.Application.Fork.Oracle.difference(of: "x", from: root, to: root) }
                    #expect(error.map { "\($0)" } == "git diff on x ended exited(code: 128): broken\n")
                }
            }
        }

        @Test
        func `the lines of a difference start at its first hunk and end with its last line`() async throws {
            let stage = try Fleet.Application.Stage()
            for (side, text) in [("a", "1\n2\n"), ("b", "1\n3\n")] { try stage.write(text, to: "\(side)/x") }
            #expect(try await Oracle.difference(of: "x", from: "\(stage.root)/a", to: "\(stage.root)/b") == ["@@ -1,2 +1,2 @@", " 1", "-2", "+3"])
        }

        @Test
        func `an original whose manifest declares no test target runs with the fork's, and its failures are no gap`() async throws {
            let bare = "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"m\", targets: [.target(name: \"M\")])\n"
            let named = Judged.manifest.replacing("\"M Tests\", dependencies: [\"M\"]", with: "\"M.Tests\", dependencies: [\"M\"], path: \"Tests\", exclude: [\"Header\"], sources: [\"Unit\"]")
                .replacing("])])\n", with: "]), .testTarget(name: \"Gone\"), .testTarget(name: \"Far\", path: \"Far\")])\n")
            let judged = try await Judged(
                original: ["Package.swift": bare, "Tests/Unit/T.swift": "import Testing\n"],
                fork: ["Package.swift": named, "Tests/Unit/T.swift": "import Testing\n", "Tests/Header/A.h": "header\n", "Tests/Gone/G.swift": "import Testing\n", "Far/F.swift": "import Testing\n"],
                answers: ["run": "failing='M_Tests.S/a()'"]
            )
            _ = try await judged.judge()
            let manifest = try judged.stage.text("work/rule-forks-a-m/original/Package.swift")
            #expect(manifest.contains(#".testTarget(name: "M.Tests""#))
            #expect(!manifest.contains(#"name: "Gone""#))
            #expect(manifest.contains("target.type == .test && target.name.contains(\".\")"))
            #expect(try judged.stage.text("work/rule-forks-a-m/original/Tests/Header/A.h") == "header\n")
            #expect(try judged.stage.text("work/rule-forks-a-m/package/Package.swift").contains("target.type == .test && target.name.contains(\".\")"))
        }

        @Test
        func `the original's test folders take the place of the fork's wherever they are, and all else is the fork's`() async throws {
            func manifest(_ targets: Swift.String) -> Swift.String { "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"m\", targets: [\(targets)])\n" }
            let deep = ".testTarget(name: \"Deep\", path: \"Code/A/Tests\"), .testTarget(name: \"Beside\", path: \"BesideTests\"), .testTarget(name: \"M Tests\")"
            let texts = ["Code/A/Tests/D.swift", "Code/A/A.swift", "Code/B.swift", "BesideTests/B.swift", "Tests/M Tests/T.swift", "Sources/M/M.swift", "Note.txt"]
            func files(_ side: Swift.String, _ manifest: Swift.String) -> [Swift.String: Swift.String] {
                Swift.Dictionary(uniqueKeysWithValues: texts.map { ($0, "// \(side)\n") }).merging(["Package.swift": manifest], uniquingKeysWith: { $1 })
            }
            var fork = files("fork", manifest(deep + ", .testTarget(name: \"Own\"), .testTarget(name: \"Side\", path: \"SideTests\")"))
            for file in ["Tests/Own/O.swift", "Tests/Data/x.json", "Tests/Loose/L.swift", "Package.resolved", ".build/x", "SideTests/S.swift"] { fork[file] = "// fork\n" }
            let judged = try await Judged(original: files("original", manifest(deep)), fork: fork)
            _ = try await judged.judge()
            func text(_ file: Swift.String) -> Swift.String? { Fleet.CI.Command.text(atPath: "\(judged.work)/package/\(file)") }
            for file in ["Code/A/Tests/D.swift", "BesideTests/B.swift", "Tests/M Tests/T.swift"] { #expect(text(file) == "// original\n", "\(file)") }
            for file in ["Code/A/A.swift", "Code/B.swift", "Sources/M/M.swift", "Note.txt", "Tests/Own/O.swift", "Tests/Data/x.json", "SideTests/S.swift"] {
                #expect(text(file) == "// fork\n", "\(file)")
            }
            for file in ["Package.resolved", ".build/x", "Tests/Loose/L.swift"] { #expect(text(file) == nil, "\(file)") }
            #expect(try !File(Fleet.Application.Compose.path("\(judged.work)/package/Tests/Data")).stat.isSymlink)
        }

        @Test
        func `a failed build in a folder of the original beside Tests sets that file aside, and the fork's own stops the command`() async throws {
            let beside = Judged.manifest.replacing(".testTarget(name: \"M Tests\", dependencies: [\"M\"])", with: ".testTarget(name: \"M Tests\", path: \"MTests\"), .testTarget(name: \"Own\")")
            let files = ["Package.swift": beside.replacing(", .testTarget(name: \"Own\")", with: ""), "MTests/T.swift": "import Testing\n", "MTests/U.swift": "x\n"]
            let ours = ["Package.swift": beside, "MTests/T.swift": "import Testing\n", "Tests/Own/O.swift": "import Testing\n"]
            func error(_ file: Swift.String) -> Swift.String { "[ -e \"\(file)\" ] && { echo \"\(file):1:2: error: no\"; exit 1; }" }
            let judged = try await Judged(
                original: files,
                fork: ours,
                answers: ["tests-fork": error("${PWD%/package}/upstream/MTests/U.swift").replacing("[ -e \"${PWD%/package}/upstream", with: "[ -e \"$PWD")]
            )
            _ = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["compile MTests/U.swift: no"])
            let own = try await Judged(original: files, fork: ours, answers: ["tests-fork": error("$PWD/Tests/Own/O.swift")])
            #expect(try await own.judge(exit: 2).contains { $0.contains("build 1 failed outside the upstream's tests: fork/Tests/Own/O.swift:1:2: error: no") })
        }
    }
#endif
