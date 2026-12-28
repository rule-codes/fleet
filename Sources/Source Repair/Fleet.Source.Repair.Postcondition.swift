#if Command
    extension Fleet.Source.Repair {
        package enum Postcondition: Hashable, Sendable {
            case file(path: Swift.String, digest: Swift.String)
            case absent(path: Swift.String)
        }
    }
#endif
