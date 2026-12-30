#if Command
    internal import Fleet

    extension Fleet.Counted.Forward {
        package enum Part: Sendable, Hashable {
            case text(Swift.String)
            case stored(Swift.String)
            case parameter(Swift.Int, fallback: Swift.String?)
            case produced(Swift.Int)
            case result
        }
    }
#endif
