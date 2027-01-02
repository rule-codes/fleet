#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Fleet
    import Fleet_Fork
    import Fleet_Source
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Fork.Own Tests` {
        @Test(arguments: ["Sources", "Source", "src", "srcs"])
        func `a package's sources are read from each folder SwiftPM looks in`(folder: Swift.String) throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-own-tests", key: folder, suffix: "")
            let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-own-root-"))
            defer { try? root.delete.recursive() }
            try Fleet.Application.Compose.make("\(root.path)/\(folder)/Library")
            try Fleet.Application.Compose.make("\(root.path)/Tests")
            try Fleet.Application.Compose.write("public import Foundation\n", at: "\(root.path)/\(folder)/Library/A.swift")
            try Fleet.Application.Compose.write("", at: "\(root.path)/Tests/B.swift")

            let files = try Fleet.Application.Fork.Own.sources(of: "\(root.path)")

            #expect(files.map(\.path) == ["\(folder)/Library/A.swift"])
            #expect(Fleet.Source.Surface.upstream(of: files).imports == ["Library": ["Foundation"]])
        }

        @Test func `the only target of a manifest may hold its sources in the folder SwiftPM looks in`() throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-own-tests", key: "only", suffix: "")
            let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-own-only-"))
            defer { try? root.delete.recursive() }
            try Fleet.Application.Compose.make("\(root.path)/Sources")
            try Fleet.Application.Compose.make("\(root.path)/Other")
            try Fleet.Application.Compose.write(
                "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"m\", targets: [.target(name: \"Library\")])\n",
                at: "\(root.path)/Package.swift"
            )
            try Fleet.Application.Compose.write("", at: "\(root.path)/Sources/A.swift")
            try Fleet.Application.Compose.write("", at: "\(root.path)/Other/B.swift")

            let layout = try #require(try Fleet.Application.Fork.Own.layout(of: "\(root.path)"))

            #expect(layout.folders == ["Sources": "Library"])
            #expect(try Fleet.Application.Fork.Own.sources(of: "\(root.path)", in: layout).map(\.path) == ["Sources/A.swift"])
        }

        #if !os(Windows)
            static func stage() async throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.write("public struct A {}\n", to: "origin/acme/m/Sources/M/M.swift")
                _ = try await stage.repository("origin/acme/m", tags: ["1.0.0"])
                try stage.write("public struct A {}\npublic struct B {\n    public var a: A\n}\n", to: "fork/Sources/M/M.swift")
                try stage.write("public struct C {}\n", to: "fork/Sources/M/notes.txt")
                try stage.write(#"{"placement":[{"repository":"rule-forks/m","class":"fork","upstream":"https://github.com/acme/m","matches":"1.0.0"}]}"#, to: "inventory.json")
                return stage
            }

            @Test(.hang)
            func `a fork's own declarations are counted beside those of the version it matches`() async throws {
                let stage = try await Self.stage()
                let head = try await stage.repository("fork", origin: "https://github.com/rule-forks/m")
                let options = ["fork", "own", "--inventory", "\(stage.root)/inventory.json"]
                let shown = try await stage.run(options, in: "fork", environment: stage.redirected)
                #expect(
                    shown.out.hasSuffix(
                        "\nrule-forks/m@\(head.prefix(12)): 3 declarations of its own in 4 lines; https://github.com/acme/m 1.0.0: 1 declarations in 1 lines\n"
                    ),
                    "\(shown.out)"
                )
                #expect(try !stage.exists("rule-fork-own/rule-forks-m/upstream"))
                let written = try await stage.run(options + ["--json", "--work", "\(stage.root)/w", "fork", "none"], exit: 2, environment: stage.redirected)
                let lines = written.out.split(separator: "\n")
                #expect(lines.first?.hasPrefix(#"{"repository":"rule-forks/m","revision":"\#(head)","upstream":"https://github.com/acme/m","matches":"1.0.0","declarations":3,"#) == true)
                #expect(lines.last?.hasPrefix("rule codes fork own: none: not measured: ") == true)
                #expect(try stage.exists("w/rule-forks-m"))
            }

            @Test
            func `the files of a folder are named from the checkout, and a folder that is not there has none`() async throws {
                let stage = try await Self.stage()
                let root = "\(stage.root)/fork"
                #expect(try Fleet.Application.Fork.Own.paths(of: root, under: "Sources") == ["Sources/M/M.swift"])
                #expect(try Fleet.Application.Fork.Own.paths(of: root, under: "") == ["Sources/M/M.swift"])
                #expect(try Fleet.Application.Fork.Own.paths(of: root, under: "Source").isEmpty)
                #expect(try Fleet.Application.Fork.Own.sources(of: root, under: "Sources/M").map(\.path) == ["Sources/M/M.swift"])
            }
        #endif
    }
#endif
