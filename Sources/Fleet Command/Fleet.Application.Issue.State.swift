#if Command
    import Fleet

    extension Fleet.Application.Issue {
        package enum State: Swift.String, Sendable {
            case open
            case closed
            case unread
        }
    }
#endif
