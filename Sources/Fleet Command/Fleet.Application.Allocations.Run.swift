#if Command
    import Fleet

    extension Fleet.Application.Allocations {
        struct Run {
            let text: Swift.String
            let passed: Swift.Bool
            let begun: [Swift.String]
        }
    }

    extension Fleet.Application.Allocations.Run {
        var isSilent: Swift.Bool { text.contains(Fleet.Application.Compose.silent) }
    }
#endif
