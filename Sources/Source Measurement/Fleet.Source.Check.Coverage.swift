#if Command
    extension Fleet.Source.Check {
        package enum Coverage: Hashable, Sendable {
            case measured
            case unmeasured(Fleet::Fleet.Source.Reason)
        }
    }
#endif
