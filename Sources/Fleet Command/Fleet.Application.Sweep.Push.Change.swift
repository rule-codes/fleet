#if Command
    import Fleet

    extension Fleet.Application.Sweep.Push {
        enum Change: Sendable {
            case patch(Swift.String)
            case readme(Swift.String)
            case licence(Swift.String)
            case ignore(Swift.String)
        }
    }

    extension Fleet.Application.Sweep.Push.Change {
        var file: Swift.String {
            switch self {
            case .patch(let file), .readme(let file), .licence(let file), .ignore(let file): file
            }
        }
    }
#endif
