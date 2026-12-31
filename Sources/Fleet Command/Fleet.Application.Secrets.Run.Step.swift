#if Command
    import Fleet

    extension Fleet.Application.Secrets.Run {
        struct Step: Swift.Hashable {
            var kind: Fleet.Application.Secrets.Entry.Kind
            let line: Swift.String
            let function: Swift.String
            let what: Swift.String
            let mark: Swift.String?
            let earlier: Swift.String?
            var isRead = false
        }
    }

    extension Fleet.Application.Secrets.Run.Step {
        static func kind(_ kind: Swift.String, isSecret: Swift.Bool) -> Fleet.Application.Secrets.Entry.Kind {
            guard isSecret else { return .unknown }
            return switch kind {
            case "UninitCondition": .branch
            case "UninitValue": .address
            default: .unknown
            }
        }
    }
#endif
