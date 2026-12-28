#if Command
    import Fleet
    import Fleet_Counted

    extension Fleet.Application.Allocations {
        enum Settled {
            case ran
            case failed([Swift.String])
            case stopped(Swift.String)
            case notbuilt([Swift.String], [Swift.String])
        }
    }

    extension Fleet.Application.Allocations.Settled {
        var cause: Swift.String? {
            switch self {
            case .ran: nil
            case .stopped(let reason): reason
            case .failed(let reasons), .notbuilt(_, let reasons): Fleet::Fleet.Counted.Outcome.cause(reasons)
            }
        }

        var isRun: Swift.Bool {
            switch self {
            case .ran, .stopped: true
            case .failed, .notbuilt: false
            }
        }
    }
#endif
