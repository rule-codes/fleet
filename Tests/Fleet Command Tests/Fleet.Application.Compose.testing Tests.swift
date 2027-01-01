#if Command && os(macOS)
    import File_System
    import Process
    import Fleet
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Compose.testing Tests` {
        @Test(.hang)
        func `a test that needs a newer macOS than its package states compiles in the composition, as SwiftPM compiles it`() async throws {
            let root = "/tmp/rule-compose-testing-\(Swift.UInt64.random(in: .min ... .max))"
            defer {
                do { try File.System.Delete.delete(at: File.Path("\(root)"), contents: .deleted) } catch {}
            }
            let checkout = "\(root)/lens"
            for folder in ["Sources/Lens", "Tests/Lens Tests"] {
                try File.Directory(File.Path("\(checkout)/\(folder)")).create.recursive()
            }
            try File(File.Path("\(checkout)/Package.swift")).write.atomic(
                """
                // swift-tools-version: 6.0
                import PackageDescription

                let package = Package(
                    name: "lens",
                    platforms: [.macOS(.v12)],
                    targets: [.target(name: "Lens"), .testTarget(name: "Lens Tests", dependencies: ["Lens"])]
                )
                """
            )
            try File(File.Path("\(checkout)/Sources/Lens/Lens.swift")).write.atomic("public let lens = 1\n")
            try File(File.Path("\(checkout)/Tests/Lens Tests/LensTests.swift")).write.atomic(
                "import Testing\n\n@Test func waits() { let limit: Duration = .seconds(1); #expect(limit > .zero) }\n"
            )
            let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(File.Path("\(checkout)")))
            let testing = try #require(try await Fleet.Application.Compose.testing())
            let composition = try Fleet::Fleet.Composition([member], testing: testing)
            let composed = File.Directory(File.Path("\(root)/composed"))
            try composition.write(into: composed)
            let build = try await Fleet.Application.Compose(repositories: [checkout], into: "\(composed.path)").swift(
                ["build", "--build-tests"],
                in: composed,
                log: "\(root)/build.log"
            )
            let errors = build.text.split(whereSeparator: \.isNewline).filter { $0.contains("error:") }
            #expect(build.status == .exited(code: 0), "\(errors.joined(separator: "\n"))")
        }
    }
#endif
