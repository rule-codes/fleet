#if Command
    import Rule
    import Rule_Counted

    extension Rule.Application.Allocations {
        enum Settled {
            case ran
            case failed([Swift.String])
            case stopped(Swift.String)
            case notbuilt([Swift.String], [Swift.String])
        }
    }

    extension Rule.Application.Allocations.Settled {
        var cause: Swift.String? {
            switch self {
            case .ran: nil
            case .stopped(let reason): reason
            case .failed(let reasons), .notbuilt(_, let reasons): Rule::Rule.Counted.Outcome.cause(reasons)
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
