#if Command
    #if !os(Windows)
        import Fleet_Command_Test_Support
        import Environment
        import Fleet
        import Fleet_Limits
        import Standard_Library_Extensions_Test_Support
        import Fleet_Test_Support
        import Testing

        @testable import Fleet_Command

        @Suite struct `Fleet.Application.Test.Run Tests` {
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
                    let stream = CommandLine.arguments.first { $0.contains("/swiftpm-test-output-") } ?? ""
                    var status = stat()
                    while stat(stream, &status) != 0 || status.st_nlink < 2 { try await Task.sleep(for: .milliseconds(100)) }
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
                defer { Fleet.Application.Sweep.remove(made) }
                for directory in ["Tests/Kit Tests", "Tests/Other Tests"] { try Fleet.Application.Compose.make("\(made)/\(directory)") }
                let root = "\(try Fleet.Application.Rename.resolved(made))"
                try Fleet.Application.Compose.write(Self.manifest, at: "\(root)/Package.swift")
                try Fleet.Application.Compose.write(Self.kit, at: "\(root)/Tests/Kit Tests/Kit Tests.swift")
                try Fleet.Application.Compose.write(Self.other, at: "\(root)/Tests/Other Tests/Other Tests.swift")
                let built = try await Fleet.Application.Sweep.Lint.run(["swift"] + Fleet.Application.Test.Limits.build + ["--package-path", root])
                try #require(built.code == 0, "\(built.out)\(built.err)")
                let test = ["test", "-c", "release", "--enable-all-traits", "--skip-build"]

                let slow = try await Fleet.Application.Test.Run.tests(test + ["--filter", "slow"], in: root)
                #expect(slow.code == 0)
                #expect(slow.lines == [])

                let hung = try await Fleet.Application.Test.Run.tests(test + ["--filter", "slow|hangs"], in: root, limit: .seconds(90))
                #expect(hung.code == Fleet.Application.Test.Run.late)
                #expect(
                    hung.lines == [
                        "the tests did not end within 90 s, so they were stopped; begun and not ended:", "  hangs() (Tests/Kit Tests/Kit Tests.swift:7)",
                    ]
                )

                let killed = try await Fleet.Application.Test.Run.tests(test + ["--filter", "slow|dies"], in: root)
                #expect(killed.code != 0)
                #expect(killed.lines.first?.hasPrefix("the test program Kit Tests ended before its tests did, ") == true, "\(killed.lines)")
                #expect(killed.lines.count == 2)
                #expect(killed.lines.last == "  dies() (Tests/Kit Tests/Kit Tests.swift:8)")
            }

            @Test(.hang)
            func `a run is told by its code, its log and its folder of its own, which is gone after it`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", "echo \"unexpected signal code 6\"; ls \"$TMPDIR\" > \"$TMPDIR/seen\"; exit 3")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root, ["TEMP": "/no such folder"])
                        let run = try await Fleet.Application.Test.Run.tests(["test"], in: root)
                        #expect(run.code == 3 && !run.isLate && run.limit == Fleet::Fleet.Limits.tests)
                        #expect(run.log.contains("unexpected signal code 6"))
                        #expect(run.programs.map(\.name) == ["of the package"])
                    }
                }
                #expect(try stage.text("seen").contains("rule-test-"))
                let left = try Fleet.Application.Sweep.Graph.entries(of: stage.root)
                #expect(!left.contains { $0.hasPrefix("rule-test-") })
                #expect(try stage.calls == ["swift test --event-stream-version 6.3 --event-stream-output-path \(stage.calls.first?.split(separator: " ").last ?? "")"])
            }

            @Test(.hang)
            func `a run whose shell is killed has the signal's code, and what it left is read`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool(
                    "swift",
                    """
                    for word; do last=$word; done
                    folder=${last%/*}
                    echo "$folder" > '\(stage.root)/folder'
                    echo '{"kind": "event", "payload": {"kind": "runStarted"}}' > "$folder/event-stream-odd.jsonl"
                    kill -KILL $PPID
                    """
                )
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root, ["TEMP": root])
                        try Environment.write.unset("TMPDIR")
                        let run = try await Fleet.Application.Test.Run.tests(["test"], in: root)
                        #expect(run.code == 137 && !run.isLate && run.killed == 0 && run.log.isEmpty)
                        #expect(run.programs.map(\.name) == ["event-stream-odd.jsonl"])
                    }
                }
                #expect(try stage.text("folder").hasPrefix("\(stage.root)/rule-test-"))
            }

            @Test(.hang)
            func `without a temporary folder of the environment the run's folder is in tmp`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", "for word; do last=$word; done; echo \"$last\" > '\(stage.root)/file'")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root, ["TEMP": ""])
                        try Environment.write.unset("TMPDIR")
                        #expect(try await Fleet.Application.Test.Run.tests(["test"], in: root).code == 0)
                    }
                }
                #expect(try stage.text("file").hasPrefix("/tmp/rule-test-"))
            }

            @Test
            func `tests in a folder that is not there cannot be run`() async throws {
                do throws(Fleet.Error) {
                    _ = try await Fleet.Application.Test.Run.tests(["test"], in: "/no such folder")
                    Issue.record("tests ran in a folder that is not there")
                } catch {
                    #expect("\(error)".contains("cannot run swift test: "))
                }
            }
        }
    #endif
#endif
