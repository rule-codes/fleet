#if Command
    internal import Fleet

    extension Fleet.Composition {
        package enum Deprecations: Swift.Sendable {
            case stated
            case warnings
        }
    }
#endif
