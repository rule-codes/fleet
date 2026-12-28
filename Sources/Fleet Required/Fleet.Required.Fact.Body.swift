#if Command
    internal import Fleet

    extension Fleet.Required.Fact {
        package enum Body: Hashable, Sendable {
            case absent
            case stored
            case constant
            case assigning
            case written
        }
    }
#endif
