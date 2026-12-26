#if Command
    import JSON
    internal import Rule

    extension Rule.Hook {
        package enum Answer: Swift.Hashable {
            case denied(Swift.String)
            case noted(Swift.String)
        }
    }

    extension Rule.Hook.Answer {
        package var text: Swift.String {
            let stated: [(Swift.String, JSON)] =
                switch self {
                case .denied(let reason): [("permissionDecision", .string("deny")), ("permissionDecisionReason", .string(reason))]
                case .noted(let note): [("additionalContext", .string(note))]
                }
            return JSON.object([("hookSpecificOutput", .object([("hookEventName", .string("PreToolUse"))] + stated))]).serialize() + "\n"
        }
    }
#endif
