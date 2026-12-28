#if Command
    internal import Fleet

    extension Fleet.Fork.Oracle.Gap {
        package enum Kind: Swift.String, Swift.Sendable, Swift.Hashable {
            case target
            case compile
            case test
            case run
        }
    }
#endif
