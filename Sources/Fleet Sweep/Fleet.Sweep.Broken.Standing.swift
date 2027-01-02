#if Command
    internal import Fleet

    extension Fleet.Sweep.Broken {
        package enum Standing: Swift.Sendable, Swift.Equatable {
            case owed
            case retried
            case moved
            case held
        }
    }
#endif
