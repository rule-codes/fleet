#if Command && !os(Windows)
    import Byte
    import Guidance
    import JSON
    import Fleet
    @testable import Fleet_Delivery
    import Fleet_Hook
    import Fleet_Shell_Test_Support
    import Testing

    extension Fleet.Delivery.Program {
        @Suite struct Test {
            typealias Fixture = Fleet.Delivery.Fixture

            @Test func `the verbs answer in fixed words with their exit codes`() throws {
                let fixture = try Fixture()
                let program = Fleet.Delivery.Program(hook: fixture.hook { _ in nil })
                func run(_ arguments: Swift.String...) -> Fleet.Hook.Outcome { program.run(arguments) { [] } }
                #expect(run("status").output == "on\n")
                #expect(run("off").status == 0)
                #expect(run("status").output == "off\n")
                #expect(run("on").output == "On.\n")
                #expect(run("status").output == "on\n")
                #expect(run("back", "sql") == .init(output: "This machine holds no earlier version of sql.\n", status: 1))
                #expect(run().status == 0)
                #expect(run("other").status == 2)
            }

            @Test func `the hook reads a payload and answers in one object`() throws {
                let fixture = try Fixture()
                let program = Fleet.Delivery.Program(hook: fixture.hook { _ in Fixture.served(["sql": Fixture.long]) })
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
                let program = Fleet.Delivery.Program(hook: fixture.hook { _ in nil })
                #expect(program.run(["hook"]) { payload.utf8.map(Byte.init(bitPattern:)) } == .init())
            }

            @Test func `a text is turned back by name, and the use is told`() throws {
                let fixture = try Fixture()
                let program = Fleet.Delivery.Program(hook: fixture.hook { _ in nil })
                for text in ["one", "two"] { _ = program.hook.store.current(.init(id: "sql", text: text, facts: [])) }
                #expect(
                    program.run(["back", "sql"]) { [] }
                        == .init(output: "sql is shown in version \(Fixture.version("one")) until rule.codes serves another.\n")
                )
                let usage = "usage: guidance-delivery off | on | status | back <text> | hook\n"
                #expect(program.run([]) { [] } == .init(output: usage))
                #expect(program.run(["back"]) { [] } == .init(output: usage, status: 2))
                #expect(
                    program.run(["off"]) { [] }
                        == .init(output: "Off for every session on this machine, from its next call. `guidance-delivery on` switches it on.\n")
                )
            }
        }
    }
#endif
