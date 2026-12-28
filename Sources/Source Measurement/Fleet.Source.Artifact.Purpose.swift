#if Command
    extension Fleet.Source.Artifact {
        package enum Purpose: Hashable, Sendable {
            case governedSource
            case generatedPolicy
            case control(Control)
        }
    }

    extension Fleet.Source.Artifact.Purpose: JSON.Coded {

        package static var coder: Coder { Coder() }
    }
#endif
