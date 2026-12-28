#if Command
    import Fleet

    extension Fleet.Application.Sweep.Expiry {
        package enum Verdict: Equatable, Sendable {
            case valid(left: Swift.Int)
            case expiring(left: Swift.Int)
            case expired
        }
    }
#endif
