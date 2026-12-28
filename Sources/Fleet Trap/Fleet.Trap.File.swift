#if Command
    internal import Path
    internal import Fleet

    extension Fleet.Trap {
        struct File: Hashable {
            let package: Swift.String
            let path: Path::Path
        }
    }
#endif
