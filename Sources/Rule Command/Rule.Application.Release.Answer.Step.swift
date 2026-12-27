#if Command
    import Rule
    import Version

    extension Rule.Application.Release.Answer {
        enum Step: Swift.Sendable, Swift.Equatable {
            case stays
            case last
            case middle
            case unread
        }
    }
#endif
