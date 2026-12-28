#if Command
    import Command
    import Rule
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Rule_Command

    private func rule(_ argv: [Swift.String]) throws(Command.Error) -> Rule.Application.Program {
        try Command.parse(Rule.Application.Program.self, from: argv, initial: .codes(.init(Rule.Application.Lint())))
    }

    @Suite
    struct `Rule.Application.Program Tests` {
        @Test
        func `rule codes ci forwards its arguments`() throws {
            guard case .codes(let codes) = try rule(["codes", "ci", "--", "package", "validate", "--repository", "rule-codes/buffer"]),
                let command = codes.step as? Rule.CI.Command
            else {
                Issue.record("rule codes ci parsed as another verb")
                return
            }
            #expect(Array(command.arguments.suffix(3)) == ["validate", "--repository", "rule-codes/buffer"])
        }

        @Test
        func `rule codes lint takes its flags`() throws {
            guard case .codes(let codes) = try rule(["codes", "lint", "--fix"]), let command = codes.step as? Rule.Application.Lint else {
                Issue.record("rule codes lint parsed as another verb")
                return
            }
            #expect(command.fix)
        }

        @Test
        func `rule alone and rule codes alone name a subcommand instead of running one`() {
            #expect(throws: Command.Error.self) { _ = try rule([]) }
            #expect(throws: Command.Error.self) { _ = try rule(["codes"]) }
            #expect(throws: Command.Error.self) { _ = try rule(["ci"]) }
        }

        @Test
        func `rule names its commit as its version only where it was built from one`() {
            #expect(Rule.Application.Program.version(built: "") == nil)
            #expect(Rule.Application.Program.version(built: "0a1b").map { "\($0)" } == "0a1b")
        }

        #if !os(Windows)
            @Test(.hang)
            func `rule codes runs the command it names`() async throws {
                let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                    await Command.main(Rule.Application.Program.self, initial: .version(.init()), arguments: ["codes", "words"])
                }
                let printed = Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self)
                #expect(printed.contains("`unshare()`"))
            }
        #endif
    }
#endif
