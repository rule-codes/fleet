#if Command
    import Fleet

    extension Fleet.Application.Sweep.Fetch {
        enum Answer: Sendable, Equatable {
            case address(Swift.String)
            case refused
            case lost
        }
    }
#endif
