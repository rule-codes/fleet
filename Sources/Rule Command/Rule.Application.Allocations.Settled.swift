#if Command
    import Rule

    extension Rule.Application.Allocations {
        enum Settled {
            case ran
            case failed([Swift.String])
            case stopped(Swift.String)
            case notbuilt([Swift.String], [Swift.String])
        }
    }

    extension Rule.Application.Allocations.Settled {
        var isRun: Swift.Bool {
            switch self {
            case .ran, .stopped: true
            case .failed, .notbuilt: false
            }
        }
    }
#endif
