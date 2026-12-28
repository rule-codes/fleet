#if Command
    internal import Fleet

    extension Fleet.Composition {
        package enum Traits: Swift.Sendable {
            case declared
            case defaults
        }
    }
#endif
