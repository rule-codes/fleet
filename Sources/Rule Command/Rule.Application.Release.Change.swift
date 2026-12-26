#if Command
    import Rule

    extension Rule.Application.Release {
        enum Change: Swift.Sendable, Swift.Hashable {
            case none
            case other(Swift.String)
            case breaking(Swift.String)
            case unread(Swift.String)
        }
    }
#endif
