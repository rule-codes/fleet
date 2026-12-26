#if Command
    package import Rule

    extension Rule.Composition.Imported {
        package enum Reach: Swift.Int, Swift.Sendable, Swift.Hashable, Swift.Comparable {
            case hidden
            case shown
            case exported

            package static func < (left: Rule.Composition.Imported.Reach, right: Rule.Composition.Imported.Reach) -> Swift.Bool { left.rawValue < right.rawValue }
        }
    }
#endif
