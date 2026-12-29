#if Command
    internal import Fleet

    extension Fleet.Reason {
        package enum Fault: Swift.String, CaseIterable {
            case changed = "its code changed or is gone"
            case shared = "another place has the same digest"
            case needless = "its place needs no reason"
        }
    }

    extension Fleet.Reason.Fault {
        package var spelled: Swift.String { rawValue }
    }
#endif
