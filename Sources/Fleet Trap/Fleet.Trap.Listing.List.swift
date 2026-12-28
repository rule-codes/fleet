#if Command
    internal import Fleet

    extension Fleet.Trap.Listing {
        enum List: Hashable {
            case places
            case undecided
            case stated
            case harmless
        }
    }
#endif
