#if Command
    package import Fleet

    extension Fleet.Required.Obligation {
        package enum State: Hashable, Sendable {
            case met(Fleet.Required.Test)
            case elsewhere(Fleet.Required.Test)
            case unmet
        }
    }
#endif
