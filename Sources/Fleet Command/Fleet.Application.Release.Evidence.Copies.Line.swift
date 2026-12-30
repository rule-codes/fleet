#if Command
    import Fleet

    extension Fleet.Application.Release.Evidence.Copies {
        struct Line: Swift.Sendable, Swift.Equatable {
            let number: Swift.Int
            let text: Swift.String
        }
    }
#endif
