#if Command
    import Fleet

    extension Fleet.Application.Sweep.Push {
        enum Change: Sendable {
            case patch(Swift.String)
            case readme(Swift.String)
        }
    }

    extension Fleet.Application.Sweep.Push.Change {
        var file: Swift.String {
            switch self {
            case .patch(let file), .readme(let file): file
            }
        }
    }
#endif
