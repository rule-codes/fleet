#if Command && !os(Windows)
    import Byte
    import JSON
    import Rule
    @testable import Rule_Delivery
    import Rule_Hook
    import Rule_Shell_Test_Support
    import Testing

    extension Rule.Delivery.Program {
        @Suite struct Test {
            typealias Fixture = Rule.Delivery.Fixture

            @Test func `the verbs answer in fixed words with their exit codes`() throws {
                let fixture = try Fixture()
                let program = Rule.Delivery.Program(hook: fixture.hook { _ in nil })
                func run(_ arguments: Swift.String...) -> Rule.Hook.Outcome { program.run(arguments) { [] } }
                #expect(run("status").output == "on\n")
                #expect(run("off").status == 0)
                #expect(run("status").output == "off\n")
                #expect(run("on").output == "On.\n")
                #expect(run("back", "sql") == .init(output: "This machine holds no earlier version of sql.\n", status: 1))
                #expect(run().status == 0)
                #expect(run("other").status == 2)
            }

            @Test func `the hook reads a payload and answers in one object`() throws {
                let fixture = try Fixture()
                let program = Rule.Delivery.Program(hook: fixture.hook { _ in Fixture.served(["sql": Fixture.long]) })
                let payload = """
                    {"session_id":"s","hook_event_name":"PreToolUse","tool_name":"Write","cwd":"/",\
                    "tool_input":{"file_path":"\(fixture.scratch.package)/Sources/Shop SQL/New.swift","content":""}}
                    """
                let outcome = program.run(["hook"]) { payload.utf8.map(Byte.init(bitPattern:)) }
                let answer = try JSON.parse(outcome.output)["hookSpecificOutput"]
                #expect(Swift.String(answer["hookEventName"] as JSON?) == "PreToolUse")
                #expect(Swift.String(answer["permissionDecision"] as JSON?) == "deny")
                #expect(Swift.String(answer["permissionDecisionReason"] as JSON?)?.contains("[end of sql, version ") == true)
                #expect(outcome.status == 0)
            }

            @Test(arguments: ["", "[]", "not JSON", "{}"])
            func `an unreadable payload passes in silence`(payload: Swift.String) throws {
                let fixture = try Fixture()
                let program = Rule.Delivery.Program(hook: fixture.hook { _ in nil })
                #expect(program.run(["hook"]) { payload.utf8.map(Byte.init(bitPattern:)) } == .init())
            }
        }
    }
#endif
