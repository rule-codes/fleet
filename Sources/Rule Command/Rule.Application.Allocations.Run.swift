#if Command
    import Rule

    extension Rule.Application.Allocations {
        struct Run {
            let text: Swift.String
            let passed: Swift.Bool
            let last: Swift.String?
        }
    }

    extension Rule.Application.Allocations.Run {
        var isSilent: Swift.Bool { text.contains(Rule.Application.Compose.silent) }
    }
#endif
