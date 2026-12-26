#if Command
    import Rule

    extension Rule.Application.Sweep.Fetch {
        enum Answer: Sendable, Equatable {
            case address(Swift.String)
            case refused
            case lost
        }
    }
#endif
