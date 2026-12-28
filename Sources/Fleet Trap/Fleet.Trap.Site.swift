#if Command
    internal import Fleet

    extension Fleet.Trap {
        struct Site: Hashable {
            let body: Swift.Int
            let spot: Spot
        }
    }
#endif
