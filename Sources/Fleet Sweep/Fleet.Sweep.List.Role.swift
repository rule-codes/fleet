#if Command
    internal import Fleet

    extension Fleet.Sweep.List {
        package enum Role: Swift.String, Swift.Sendable, Swift.Equatable {
            case row
            case released
            case outside
            case package
        }
    }
#endif
