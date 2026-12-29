#if Command
    internal import Fleet

    extension Fleet.Counted.Forward {
        package enum Part: Sendable, Hashable {
            case text(Swift.String)
            case stored(Swift.String)
            case parameter(Swift.Int, fallback: Swift.String?)
            /// The value that the function a parameter takes returns, in place of the call of it.
            case produced(Swift.Int)
            /// The type the method returns, in place of the type that a leading `.init` leaves unwritten.
            case result
        }
    }
#endif
