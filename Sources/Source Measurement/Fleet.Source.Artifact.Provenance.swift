#if Command
    extension Fleet.Source.Artifact {
        package enum Provenance: Hashable, Sendable {
            case authored
            case generated(Generated)
        }
    }

    extension Fleet.Source.Artifact.Provenance: JSON.Coded {

        package static var coder: Coder { Coder() }
    }
#endif
