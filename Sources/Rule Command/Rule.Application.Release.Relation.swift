#if Command
    import Rule

    extension Rule.Application.Release {
        enum Relation: Swift.Sendable, Swift.Hashable {
            case hidden
            case shown(Swift.String)
            case unread(Swift.String)
        }
    }
#endif
