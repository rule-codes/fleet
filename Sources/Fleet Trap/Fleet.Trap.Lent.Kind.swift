#if Command
    internal import Fleet

    extension Fleet.Trap.Lent {
        enum Kind {
            case count(of: Swift.String)
            case buffer
        }
    }
#endif
