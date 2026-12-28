#if Command
    import Fleet

    extension Fleet.Application.Sweep.Macos {
        package enum Reference: Equatable, Sendable {
            case main
            case named(Swift.String)
            case commit(Swift.String)
        }
    }
#endif
