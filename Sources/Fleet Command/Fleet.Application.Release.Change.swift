#if Command
    import Fleet

    extension Fleet.Application.Release {
        enum Change: Swift.Sendable, Swift.Hashable {
            case none
            case other(Swift.String)
            case breaking(Swift.String)
            case unread(Swift.String)
        }
    }
#endif
