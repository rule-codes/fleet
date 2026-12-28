#if Command
    import Fleet

    extension Fleet.Application.Tag.Pin {
        enum Role: Swift.String, Swift.Sendable, Swift.Equatable {
            case row
            case released
            case outside
        }
    }
#endif
