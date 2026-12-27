#if Command
    internal import Rule

    extension Rule.Counted.Forward {
        package enum Part: Sendable, Hashable {
            case text(Swift.String)
            case stored(Swift.String)
            case parameter(Swift.Int, fallback: Swift.String?)
        }
    }
#endif
