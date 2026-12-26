#if Command && !os(Windows)
    package import Byte
    import JSON
    package import Rule
    package import Rule_Hook

    extension Rule.Guard {
        package struct Program {
            let `guard`: Rule.Guard
            let folder: Swift.String

            package init(home: Swift.String, folder: Swift.String) {
                self.guard = Rule.Guard(home: home)
                self.folder = folder
            }
        }
    }

    extension Rule.Guard.Program {
        package func run(_ arguments: [Swift.String], input: () -> [Byte]) -> Rule.Hook.Outcome {
            switch arguments {
            case ["hook", "PreToolUse"]:
                return .init(output: call(input()).flatMap(`guard`.reason).map { Rule.Hook.Answer.denied("write-guard: " + $0).text } ?? "")

            case ["vibe"]:
                let reason = call(input()).flatMap { `guard`.refusal($0.vibe) }
                return .init(
                    output: reason.map { JSON.object([("decision", .string("deny")), ("reason", .string("write-guard: " + $0))]).serialize() + "\n" } ?? ""
                )

            default: return .init(error: "usage: write-guard hook PreToolUse | vibe\n", status: 64)
            }
        }

        private func call(_ bytes: [Byte]) -> Rule.Hook.Call? {
            Rule.Hook.Call(bytes).map { call in
                Rule.Hook.Call(
                    session: call.session,
                    agent: call.agent,
                    event: call.event,
                    tool: call.tool,
                    input: call.input,
                    folder: call.folder ?? folder
                )
            }
        }
    }
#endif
