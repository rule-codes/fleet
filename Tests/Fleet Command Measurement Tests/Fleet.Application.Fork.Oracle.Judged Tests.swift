#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Fork.Oracle.Judged Tests` {
        typealias Judged = Fleet.Application.Stage.Judged

        static let bare = "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"m\", targets: [.target(name: \"M\")])\n"

        static let asking = "import Testing\n#if A\n#elseif B\n#endif\n"

        static func traited(_ answers: [Swift.String: Swift.String] = [:], fork: Swift.String = Judged.traited("A", "B")) async throws -> Judged {
            let tests = ["Tests/M Tests/T.swift": asking]
            return try await Judged(
                original: tests.merging(["Package.swift": Judged.traited("A", "B")], uniquingKeysWith: { $1 }),
                fork: tests.merging(["Package.swift": fork], uniquingKeysWith: { $1 }),
                answers: answers
            )
        }

        @Test
        func `the tests run once more with the traits they ask for, and a gap of that run names them`() async throws {
            let judged = try await Self.traited([
                "run": "[ \"$with\" = both ] && [ $side = fork ] && failing='M_Tests.S/a() M_Tests.S/b()'; [ -z \"$with\" ] && [ $side = fork ] && failing='M_Tests.S/b()'"
            ])
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["test M_Tests.S.b(): no", "test M_Tests.S.a(): no (with the traits A, B on)"])
            #expect(lines.contains("the tests run once more, with the traits A, B on"))
            #expect(lines.contains("the original's tests ran with the default traits, and with A, B on too; the counts are those with the default traits"))
            #expect(lines.contains { $0.contains(" test files set aside in 2 builds, ") })
            let manifest = try judged.stage.text("work/rule-forks-a-m/traits/package/Package.swift")
            #expect(manifest.contains(#".default(enabledTraits: ["A", "B"])"#))
            #expect(try judged.stage.text("work/rule-forks-a-m/traits/original/Package.swift").contains(#".default(enabledTraits: ["A", "B"])"#))
            #expect(try !judged.stage.text("work/rule-forks-a-m/package/Package.swift").contains("package.traits ="))
        }

        @Test
        func `traits that no test asks for are not tried, and a manifest that names none is left as it is`() async throws {
            let judged = try await Judged(original: ["Package.swift": Judged.traited("A"), "Tests/M Tests/T.swift": "import Testing\n"])
            #expect(try await judged.judge().contains("the original's tests ran with the default traits; the counts are those with the default traits"))
            let older = ["Package.swift": Judged.traited("A"), "Package@swift-5.9.swift": Judged.manifest, "Tests/M Tests/T.swift": Self.asking]
            let two = try await Judged(original: older, fork: older)
            _ = try await two.judge()
            #expect(try two.stage.text("work/rule-forks-a-m/traits/package/Package@swift-5.9.swift") == Judged.manifest)
        }

        @Test
        func `a trait the fork does not declare is a gap, and is not tried`() async throws {
            let judged = try await Self.traited(fork: Judged.traited("A"))
            let lines = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["run B: the fork's manifest declares no trait B, which the original's tests ask for"])
            #expect(lines.contains("the tests run once more, with the traits A on"))
        }

        @Test
        func `traits that do not build together are tried each by itself, and those with more tests give the counts`() async throws {
            let judged = try await Self.traited([
                "tests-fork": "[ \"$with\" = both ] && { echo \"$PWD/Sources/M/M.swift:1:2: error: no\"; exit 1; }",
                "list": "cat \"$TMPDIR/listed\"; [ \"$with\" = B ] && echo 'M_Tests.S/d()'; exit 0",
                "run": "[ \"$with\" = B ] && [ -z \"$filters\" ] && pass 'M_Tests.S/d()'",
            ])
            let lines = try await judged.judge()
            #expect(lines.contains { $0.hasPrefix("the tests do not run with A, B on together, so each runs by itself: ") })
            #expect(lines.contains("the original's tests ran with the default traits, and with A on too, and with B on too; the counts are those with B on too"))
            #expect(lines.contains("the original's tests: 4 listed, 4 ran, 4 passed, 0 failed, 0 skipped, 0 not measured"))
        }

        @Test
        func `a trait with which the original does not build either is left out, and that is said`() async throws {
            let broken = "echo \"$PWD/Sources/M/M.swift:1:2: error: no\"; exit 1"
            let judged = try await Self.traited(["tests-fork": "[ -n \"$with\" ] && { \(broken); }", "build-plain": broken])
            let lines = try await judged.judge()
            #expect(
                lines.contains(
                    "the original does not build with A, B on, so its tests do not run that way: Sources/M/M.swift:1:2: error: no"
                )
            )
            #expect(try judged.stage.text("work/rule-forks-a-m/traits/original-build/Package.swift").contains(#".default(enabledTraits: ["A", "B"])"#))
            #expect(lines.contains("the original does not build with A on, so its tests do not run that way: Sources/M/M.swift:1:2: error: no"))
            #expect(lines.contains("the original's tests ran with the default traits; the counts are those with the default traits"))
        }

        @Test
        func `one trait with which the original does not build leaves only the run without it`() async throws {
            let broken = "[ -n \"$with\" ] && { echo \"$PWD/Sources/M/M.swift:1:2: error: no\"; exit 1; }"
            let plain = "echo \"$PWD/Sources/M/M.swift:1:2: error: no\"; exit 1"
            let judged = try await Self.traited(["tests-fork": broken, "build-plain": plain], fork: Judged.traited("A"))
            let lines = try await judged.judge(exit: 1)
            #expect(lines.contains("the original's tests ran with the default traits; the counts are those with the default traits"))
            #expect(try !judged.stage.exists("work/rule-forks-a-m/trait-A"))
        }

        @Test
        func `one trait that only the fork cannot build stops the command`() async throws {
            let judged = try await Self.traited(["tests-fork": "[ -n \"$with\" ] && { echo \"$PWD/Sources/M/M.swift:1:2: error: no\"; exit 1; }"], fork: Judged.traited("A"))
            #expect(try await judged.judge(exit: 2).contains { $0.contains("build 1 failed outside the upstream's tests: Sources/M/M.swift:1:2: error: no") })
        }

        @Test
        func `a target the fork does not declare is a gap once`() async throws {
            let judged = try await Judged(fork: ["Package.swift": Self.bare, "Tests/M Tests/T.swift": "import Testing\n"])
            _ = try await judged.judge(exit: 1)
            #expect(try judged.gaps() == ["target M Tests: the fork's manifest declares no test target M Tests"])
        }

        @Test
        func `the fork's own tests are counted beside the original's, and an extension's by the target that lists it`() async throws {
            let own = Judged.manifest.replacing(".testTarget(name: \"M Tests\", dependencies: [\"M\"])", with: ".testTarget(name: \"M Tests\", dependencies: [\"M\"]), .testTarget(name: \"Own\")")
            let judged = try await Judged(
                ["M_Tests.S/a()", "Own.S/b()", "M.Box/Test/c()"],
                fork: ["Package.swift": own, "Tests/M Tests/T.swift": "import Testing\n", "Tests/Own/O.swift": "import Testing\n"],
                answers: ["list": "[ -n \"$product\" ] && { echo 'M_Tests.S/a()'; echo 'M.Box/Test/c()'; exit 0; }"]
            )
            let lines = try await judged.judge()
            #expect(lines.contains("the original's tests: 2 listed, 2 ran, 2 passed, 0 failed, 0 skipped, 0 not measured"))
            #expect(lines.contains { $0.contains(" 2 upstream tests and 1 of the fork's own run, ") })
            let refused = try await Judged(["M_Tests.S/a()", "M.Box/Test/c()"], answers: ["list": "[ -n \"$product\" ] && exit 4"])
            #expect(
                try await refused.judge().contains("the tests of M Tests are counted by the module their names begin with: swift test list ended exited(code: 4)")
            )
        }

        @Test
        func `classes in Objective-C are the original's tests too`() async throws {
            let judged = try await Judged(
                ["M_Tests.S/a()", "Old/testA"],
                original: [
                    "Tests/M Tests/T.swift": "import Testing\n", "Tests/M Tests/Old.m": "@implementation Old\n@end\n", "Tests/M Tests/Note.txt": "@implementation Note\n",
                ],
                answers: ["list": "[ -n \"$product\" ] && exit 4"]
            )
            #expect(try await judged.judge().contains("the original's tests: 2 listed, 2 ran, 2 passed, 0 failed, 0 skipped, 0 not measured"))
        }
    }
#endif
