#if Command
    extension Fleet.Source.Artifact {
        package enum Verdict: Sendable {
            case clean
            case findings([Fleet::Fleet.Source.Reason])
            case unmeasured([Fleet::Fleet.Source.Reason])
        }
    }

    extension Fleet.Source.Artifact.Verdict: JSON.Coded {

        package static var coder: Coder { Coder() }
    }
#endif
