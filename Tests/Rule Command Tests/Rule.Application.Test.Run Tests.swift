#if Command
    #if !os(Windows)
        import Rule
        import Rule_Limits
        import Testing

        @testable import Rule_Command

        @Suite struct `Rule.Application.Test.Run Tests` {
            static let manifest = """
                // swift-tools-version: 6.2
                import PackageDescription
                let package = Package(name: "kit", targets: [.testTarget(name: "Kit Tests"), .testTarget(name: "Other Tests")])
                """

            static let kit = """
                import Testing
                #if canImport(Darwin)
                    import Darwin
                #else
                    import Glibc
                #endif
                @Test func hangs() async throws { try await Task.sleep(for: .seconds(900)) }
                @Test func dies() async throws {
                    try await Task.sleep(for: .seconds(1))
                    _ = kill(getpid(), SIGKILL)
                    try await Task.sleep(for: .seconds(900))
                }
                """

            static let other = """
                import Testing
                @Test func slow() async throws { try await Task.sleep(for: .seconds(3)) }
                """

            @Test func `a hanging test is stopped and named, a slow one is let end, and a killed test program is named`() async throws {
                let made = "/tmp/rule-test-run-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
                defer { Rule.Application.Sweep.remove(made) }
                for directory in ["Tests/Kit Tests", "Tests/Other Tests"] { try Rule.Application.Compose.make("\(made)/\(directory)") }
                let root = "\(try Rule.Application.Rename.resolved(made))"
                try Rule.Application.Compose.write(Self.manifest, at: "\(root)/Package.swift")
                try Rule.Application.Compose.write(Self.kit, at: "\(root)/Tests/Kit Tests/Kit Tests.swift")
                try Rule.Application.Compose.write(Self.other, at: "\(root)/Tests/Other Tests/Other Tests.swift")
                let built = try await Rule.Application.Sweep.Lint.run(["swift"] + Rule.Application.Test.Limits.build + ["--package-path", root])
                try #require(built.code == 0, "\(built.out)\(built.err)")
                let test = ["test", "-c", "release", "--enable-all-traits", "--skip-build"]

                let slow = try await Rule.Application.Test.Run.tests(test + ["--filter", "slow"], in: root)
                #expect(slow.code == 0)
                #expect(slow.lines == [])

                let hung = try await Rule.Application.Test.Run.tests(test + ["--filter", "slow|hangs"], in: root, limit: .seconds(30))
                #expect(hung.code == Rule.Application.Test.Run.late)
                #expect(
                    hung.lines == [
                        "the tests did not end within 30 s, so they were stopped; begun and not ended:", "  hangs() (Tests/Kit Tests/Kit Tests.swift:7)",
                    ]
                )

                let killed = try await Rule.Application.Test.Run.tests(test + ["--filter", "slow|dies"], in: root)
                #expect(killed.code != 0)
                #expect(killed.lines.first?.hasPrefix("the test program Kit Tests ended before its tests did, ") == true, "\(killed.lines)")
                #expect(killed.lines.count == 2)
                #expect(killed.lines.last == "  dies() (Tests/Kit Tests/Kit Tests.swift:8)")
            }
        }
    #endif
#endif
