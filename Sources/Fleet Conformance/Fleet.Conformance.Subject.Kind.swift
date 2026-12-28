#if Command
    internal import Fleet

    extension Fleet.Conformance.Subject {
        package enum Kind: Sendable, Hashable {
            case `struct`
            case `enum`
        }
    }
#endif
