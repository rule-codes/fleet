#if Command
    internal import Fleet

    extension Fleet.Required.Span {
        package enum Role: Hashable, Sendable {
            case test
            case helper
            case suite
        }
    }
#endif
