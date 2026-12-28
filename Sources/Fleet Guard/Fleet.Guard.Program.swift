#if Command && !os(Windows)
    package import Byte
    package import File_System
    import JSON
    package import Fleet
    package import Fleet_Hook

    extension Fleet.Guard {
        package struct Program {
            let `guard`: Fleet.Guard
            let folder: File.Directory

            package init(home: Swift.String, folder: File.Directory) {
                self.guard = Fleet.Guard(home: home)
                self.folder = folder
            }
        }
    }

    extension Fleet.Guard.Program {
        package func run(_ arguments: [Swift.String], input: () -> [Byte]) -> Fleet.Hook.Outcome {
            switch arguments {
            case ["hook", "PreToolUse"]:
                return .init(output: call(input()).flatMap(`guard`.reason).map { Fleet.Hook.Answer.denied("write-guard: " + $0).text } ?? "")

            case ["vibe"]:
                let reason = call(input()).flatMap { `guard`.refusal($0.vibe) }
                return .init(
                    output: reason.map { JSON.object([("decision", .string("deny")), ("reason", .string("write-guard: " + $0))]).serialize() + "\n" } ?? ""
                )

            default: return .init(error: "usage: write-guard hook PreToolUse | vibe\n", status: 64)
            }
        }

        private func call(_ bytes: [Byte]) -> Fleet.Hook.Call? {
            Fleet.Hook.Call(bytes).map { call in
                Fleet.Hook.Call(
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
