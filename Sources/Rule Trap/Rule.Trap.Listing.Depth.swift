#if Command
    internal import Rule

    extension Rule.Trap.Listing {
        enum Depth {
            case values
            case below
            case all
        }
    }
#endif
