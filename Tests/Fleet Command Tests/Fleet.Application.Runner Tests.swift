#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Environment
    import Fleet
    import Fleet_Composition
    import Lint
    import Fleet_Policy
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Runner Tests` {
        typealias Runner = Fleet.Application.Runner

        @Test(arguments: [(["swift-linter"], true), (["/tools/swift-linter-1", "a"], true), (["/tools/rule"], false), (["/"], false), ([""], false), ([], false)])
        func `the program is the runner by the last part of its name`(arguments: [Swift.String], isRunner: Swift.Bool) {
            #expect(Runner.isInvoked(as: arguments) == isRunner)
        }

        static func ran(
            _ arguments: [Swift.String],
            environment: [Swift.String: Swift.String] = [:],
            exit code: Swift.Int32 = 0
        ) async throws -> Fleet.Application.Stage.Ended {
            let stage = try Fleet.Application.Stage()
            let result = await #expect(processExitsWith: .exitCode(code)) {
                [root = stage.root as Swift.String, environment = environment as [Swift.String: Swift.String], arguments = arguments as [Swift.String]] in
                try await Fleet.Policy.tested.bound {
                    try Fleet.Application.Stage.capture(into: "\(root)/ended")
                    try Fleet.Application.Stage.enter(root, environment, in: "\(root)")
                    Runner.main(["swift-linter"] + arguments)
                }
            }
            _ = try #require(result)
            return (try stage.text("ended.out"), try stage.text("ended.err"))
        }

        @Test(arguments: [("", "", false), ("rule-codes/byte", "atom", true), ("rule-codes/acme-1", "standard", false)])
        func `the catalogue says which rules do not apply in the repository that the environment names`(
            repository: Swift.String,
            kind: Swift.String,
            isLeftOut: Swift.Bool
        ) async throws {
            let out = try await Self.ran(["--catalog", "rule"], environment: ["RULE_REPOSITORY": repository, "RULE_STANDING_CLASS": kind]).out
            #expect(out.hasPrefix("bundle rule: "))
            #expect(out.contains("\n\ncomment in source ("))
            #expect(out.contains("\n  not in this repository: ") == isLeftOut)
        }

        @Test
        func `the brief catalogue names each rule on one line`() async throws {
            let brief = try await Self.ran(["--catalog", "rule", "source", "brief"]).out
            #expect(brief.hasPrefix("bundle rule: "))
            #expect(brief.contains("\ncomment in source ("))
            #expect(!brief.contains("\n  rule: "))
        }

        @Test
        func `the bundles are those the policy bakes from the environment`() async throws {
            let stage = try Fleet.Application.Stage()
            let result = await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                var policy = Fleet.Policy.tested
                policy.bundles = { read in [.init(read("RULE_BUNDLE") ?? "none"): []] }
                try Fleet.Policy.$current.withValue(policy) {
                    try Fleet.Application.Stage.capture(into: "\(root)/ended")
                    try Fleet.Application.Stage.enter(root, ["RULE_BUNDLE": "extra"], in: "\(root)")
                    Runner.main(["swift-linter", "--catalog", "extra"])
                }
            }
            _ = try #require(result)
            #expect(try stage.text("ended.out").hasPrefix("bundle extra: "))
        }

        @Test
        func `without the catalogue option the runner lints`() async throws {
            let ran = try await Self.ran([], exit: 1)
            #expect(ran.err.hasPrefix("[Lint] error: "))
        }

        @Test
        func `a bundle that the runner does not bake ends with 1 and its name`() async throws {
            #expect(try await Self.ran(["--catalog", "absent"], exit: 1).err == "this runner does not bake bundle 'absent'\n")
        }
    }
#endif
