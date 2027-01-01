#if Command
    import Fleet_Command_Test_Support
    import Command
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Policy
    import Testing

    @testable import Fleet_Command

    private func rule(_ argv: [Swift.String]) throws(Command.Error) -> Fleet.Application.Program {
        try Command.parse(Fleet.Application.Program.self, from: argv, initial: .codes(.init(Fleet.Application.Lint())))
    }

    @Suite(.tested)
    struct `Fleet.Application.Program Tests` {
        @Test(.tested)
        func `rule codes ci forwards its arguments`() throws {
            guard case .codes(let codes) = try rule(["codes", "ci", "--", "package", "validate", "--repository", "rule-codes/buffer"]),
                let command = codes.step as? Fleet.CI.Command
            else {
                Issue.record("rule codes ci parsed as another verb")
                return
            }
            #expect(Array(command.arguments.suffix(3)) == ["validate", "--repository", "rule-codes/buffer"])
        }

        @Test(.tested)
        func `rule codes lint takes its flags`() throws {
            guard case .codes(let codes) = try rule(["codes", "lint", "--fix"]), let command = codes.step as? Fleet.Application.Lint else {
                Issue.record("rule codes lint parsed as another verb")
                return
            }
            #expect(command.fix)
        }

        @Test(.tested)
        func `rule alone and rule codes alone name a subcommand instead of running one`() {
            #expect(throws: Command.Error.self) { _ = try rule([]) }
            #expect(throws: Command.Error.self) { _ = try rule(["codes"]) }
            #expect(throws: Command.Error.self) { _ = try rule(["ci"]) }
        }

        @Test(.tested)
        func `rule names its commit as its version only where it was built from one`() {
            #expect(Fleet.Application.Program.version(built: "") == nil)
            #expect(Fleet.Application.Program.version(built: "0a1b").map { "\($0)" } == "0a1b")
        }

        #if !os(Windows)
            @Test(.tested, .hang)
            func `rule codes runs the command it names`() async throws {
                let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                    await Fleet.Policy.$current.withValue(.tested) {
                        await Command.main(Fleet.Application.Program.self, initial: .version(.init()), arguments: ["codes", "words"])
                    }
                }
                let printed = Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self)
                #expect(printed.contains("`make()`"))
            }
        #endif
    }
#endif
