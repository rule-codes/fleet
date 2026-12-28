#if Command
    internal import Fleet

    extension Fleet.Fork.Closure {
        package enum Need: Swift.String, Swift.Sendable, Swift.Hashable, Swift.CaseIterable {
            case library
            case tests
        }
    }
#endif
