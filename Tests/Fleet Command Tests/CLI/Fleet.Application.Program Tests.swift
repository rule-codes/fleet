#if Command
    import Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    private func rule(_ argv: [Swift.String]) throws(Command.Error) -> Fleet.Application.Program {
        try Command.parse(Fleet.Application.Program.self, from: argv, initial: .codes(.init(Fleet.Application.Lint())))
    }

    @Suite
    struct `Fleet.Application.Program Tests` {
        @Test
        func `rule codes ci forwards its arguments`() throws {
            guard case .codes(let codes) = try rule(["codes", "ci", "--", "package", "validate", "--repository", "rule-codes/buffer"]),
                let command = codes.step as? Fleet.CI.Command
            else {
                Issue.record("rule codes ci parsed as another verb")
                return
            }
            #expect(Array(command.arguments.suffix(3)) == ["validate", "--repository", "rule-codes/buffer"])
        }

        @Test
        func `rule codes lint takes its flags`() throws {
            guard case .codes(let codes) = try rule(["codes", "lint", "--fix"]), let command = codes.step as? Fleet.Application.Lint else {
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
    }
#endif
