#if Command
    internal import Fleet

    extension Fleet.Trap {
        struct Lent {
            let kind: Kind
            let writes: Swift.Int
        }
    }

    extension Fleet.Trap.Lent {

        var reason: Swift.String {
            switch kind {
            case .count: "the library checks the count when the closure returns"
            case .buffer: "the library checks that the closure keeps the buffer"
            }
        }
    }
#endif
