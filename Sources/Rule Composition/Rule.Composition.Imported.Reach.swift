#if Command
    package import Rule

    extension Rule.Composition.Imported {
        package enum Reach: Swift.Int, Swift.Sendable, Swift.Hashable, Swift.Comparable {
            case hidden
            case shown
            case exported

            package static func < (left: Self, right: Self) -> Swift.Bool { left.rawValue < right.rawValue }
        }
    }
#endif
