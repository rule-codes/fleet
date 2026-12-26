#if Command
    import Rule

    extension Rule.Application.Issue {
        package enum State: Swift.String, Sendable {
            case open
            case closed
            case unread
        }
    }
#endif
