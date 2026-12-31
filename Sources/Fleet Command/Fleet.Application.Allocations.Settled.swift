#if Command
    import Fleet
    import Fleet_Counted

    extension Fleet.Application.Allocations {
        enum Settled {
            case ran
            case part([Swift.String])
            case failed([Swift.String])
            case stopped(Swift.String)
            case notbuilt([Swift.String], [Swift.String])
        }
    }

    extension Fleet.Application.Allocations.Settled {
        var cause: Swift.String? {
            switch self {
            case .ran, .part: nil
            case .stopped(let reason): reason
            case .failed(let reasons), .notbuilt(_, let reasons): Fleet::Fleet.Counted.Outcome.cause(reasons)
            }
        }

        var isWhole: Swift.Bool {
            switch self {
            case .ran, .part: true
            case .failed, .stopped, .notbuilt: false
            }
        }

        var isRun: Swift.Bool {
            switch self {
            case .ran, .part, .stopped: true
            case .failed, .notbuilt: false
            }
        }
    }
#endif
