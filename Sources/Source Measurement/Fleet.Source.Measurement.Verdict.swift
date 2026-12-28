#if Command
    extension Fleet.Source.Measurement {
        package enum Verdict: Sendable {
            case clean
            case findings([Fleet::Fleet.Source.Finding])
            case unmeasured([Fleet::Fleet.Source.Reason])
            case notRequested
        }
    }
#endif
