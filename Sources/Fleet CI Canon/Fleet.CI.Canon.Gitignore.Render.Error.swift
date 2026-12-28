#if Command
    import ASCII
    internal import Fleet

    extension Fleet.CI.Canon.Gitignore.Render {
        package enum Error: Swift.Error, Sendable, Equatable {
            case terminatorAbsent
            case capabilityBlockAbsent
        }
    }
#endif
