#if Command
    internal import Fleet

    extension Fleet.Required {
        enum Admission: Hashable, Sendable {
            case checked(Swift.String)
            case delegating
            case other
        }
    }
#endif
