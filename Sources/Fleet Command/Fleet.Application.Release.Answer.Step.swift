#if Command
    import Fleet
    import Version

    extension Fleet.Application.Release.Answer {
        enum Step: Swift.Sendable, Swift.Equatable {
            case stays
            case last
            case middle
            case unread
        }
    }
#endif
