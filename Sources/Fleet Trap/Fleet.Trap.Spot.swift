#if Command
    internal import Fleet

    extension Fleet.Trap {
        struct Spot: Hashable {
            let kind: Kind
            let start: Swift.Int
            let end: Swift.Int
        }
    }
#endif
