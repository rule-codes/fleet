#if Command
    internal import Fleet

    extension Fleet.Required {
        package enum Delegation: Hashable, Sendable {
            case filtering
            case fixed
            case forwarding
        }
    }
#endif
