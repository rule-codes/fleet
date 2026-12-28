#if Command
    extension Fleet.Source.Execution {
        package enum Error: Swift.Error, Sendable, Equatable {
            case duplicate(Fleet::Fleet.Source.Engine.ID)
        }
    }
#endif
