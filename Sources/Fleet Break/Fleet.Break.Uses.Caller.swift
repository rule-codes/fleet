#if Command
    internal import Fleet

    extension Fleet.Break.Uses {
        enum Caller: Sendable, Hashable {
            case hash
            case function(Swift.String)
            case other
        }
    }
#endif
