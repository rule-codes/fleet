#if Command
    import Command
    import Rule
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Rule_Command

    private func parse(
        _ argv: [Swift.String]
    ) throws(Command.Error) -> Rule.Application.CLI {
        try Command.parse(Rule.Application.CLI.self, from: argv, initial: .init(Rule.Application.Lint()))
    }

    enum `Rule.Application.CLI Tests` {}

    extension `Rule.Application.CLI Tests` {
        @Suite
        struct Test {
            @Suite struct Unit {}
            @Suite struct `Edge Case` {}
        }
    }

    extension `Rule.Application.CLI Tests`.Test.Unit {
        @Test
        func `lint selects the lint`() throws {
            let lint = try #require(try parse(["lint", "--fix"]).step as? Rule.Application.Lint)
            #expect(lint.fix)
        }

        static let verbs = [
            "lint", "ci", "shader", "compose", "workspace", "rename", "retire", "allocations", "coverage", "conformances", "laws", "benchmark",
            "standard", "unused", "waivers", "hops", "hidden", "secrets", "words", "readme", "tag", "traits", "libraries", "context", "answers",
            "test", "errors", "break", "traps",
        ]

        @Test
        func `each verb selects the command of its own name`() throws {
            let named: Swift.Set = ["compose", "rename", "retire", "tag", "workspace"]
            for verb in Self.verbs { #expect(type(of: try parse([verb] + (named.contains(verb) ? ["a"] : [])).step).configuration.name == verb) }
            #expect(try parse(["fork", "own"]).step is Rule.Application.Fork)
            #expect(try parse(["release", "check"]).step is Rule.Application.Release)
            #expect(try parse(["sweep", "heads"]).step is Rule.Application.Sweep)
        }

        #if !os(Windows)
            @Test(.hang)
            func `the command selected is the one that runs, with its options`() async throws {
                let stage = try Rule.Application.Stage()
                try stage.tool("gh", "exit 1")
                let help = try await stage.run("--help").out.split(separator: "\n")
                for verb in Self.verbs + ["fork", "release", "sweep"] { #expect(help.count { $0.hasPrefix("  \(verb) ") } == 1, "\(verb)") }
                let ended = try await stage.run("words")
                #expect(ended.out.contains("coder"))
                let refused = try await stage.run("sweep", "claim", "--kind", "linux", exit: 2)
                #expect(refused.err == "rule codes sweep claim: --kind, --platform and a repository are needed\n")
            }
        #endif
    }

    extension `Rule.Application.CLI Tests`.Test.`Edge Case` {
        @Test
        func `a bare invocation names a subcommand instead of running one`() {
            #expect(throws: Command.Error.self) {
                _ = try parse([])
            }
        }

        @Test(arguments: [
            ["sync"],
            ["build"],
            ["doctor"],
            ["inventory"],
            ["dependencies"],
            ["compose", "--consumer", "a", "--dependency", "b"],
            ["restore", "--consumer", "a", "--dependency", "b"],
            ["verify", "--consumer", "a", "--dependency", "b"],
            ["skill"],
            ["package", "build"],
            ["coherence"],
            ["conversion", "seal"],
            ["verification", "seal"],
            ["certification", "snapshot"],
            ["architecture", "validate"],
            ["source", "measure"],
            ["lint", "run"],
            ["install"],
            ["planner", "canary"],
            ["version", "tag"],
            ["github", "token"],
            ["repository", "census"],
        ])
        func `retired command surfaces are rejected`(arguments: [Swift.String]) {
            #expect(throws: Command.Error.self) {
                _ = try parse(arguments)
            }
        }
    }
#endif
