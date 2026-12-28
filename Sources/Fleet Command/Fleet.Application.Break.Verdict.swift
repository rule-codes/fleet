#if Command
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Break {
        enum Verdict: Hashable {
            case unnoticed
            case noticed
            case stopped
        }
    }

    extension Fleet.Application.Break.Verdict {
        init(code: Swift.Int) {
            switch code {
            case 0, Swift.Int(Fleet::Fleet.Limits.untested): self = .unnoticed
            case 124, 137, 152: self = .stopped
            default: self = .noticed
            }
        }
    }
#endif
