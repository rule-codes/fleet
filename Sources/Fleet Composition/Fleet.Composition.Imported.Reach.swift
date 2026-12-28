#if Command
    package import Fleet

    extension Fleet.Composition.Imported {
        package enum Reach: Swift.Int, Swift.Sendable, Swift.Hashable, Swift.Comparable {
            case hidden
            case shown
            case exported

            package static func < (left: Fleet.Composition.Imported.Reach, right: Fleet.Composition.Imported.Reach) -> Swift.Bool { left.rawValue < right.rawValue }
        }
    }
#endif
