#if Command
    extension Fleet.Source.Report {
        package enum Scope: Swift.String, Sendable, JSON.Coded {
            case workspace
            case partial
        }
    }
#endif
