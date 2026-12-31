#if Command
    internal import Fleet

    extension Fleet.Required {
        package enum Keeping: Hashable, Sendable {
            case list
            case storage(Swift.String)
            case handover(to: Swift.String, taking: Swift.String)
        }
    }
#endif
