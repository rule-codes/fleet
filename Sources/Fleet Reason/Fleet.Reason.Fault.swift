#if Command
    internal import Fleet

    extension Fleet.Reason {
        package enum Fault: Swift.String, CaseIterable {
            case changed = "its code changed or is gone"
        }
    }

    extension Fleet.Reason.Fault {
        package var spelled: Swift.String { rawValue }
    }
#endif
