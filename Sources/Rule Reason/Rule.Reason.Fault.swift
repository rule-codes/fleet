#if Command
    internal import Rule

    extension Rule.Reason {
        package enum Fault: Swift.String, CaseIterable {
            case changed = "its code changed or is gone"
        }
    }

    extension Rule.Reason.Fault {
        package var spelled: Swift.String { rawValue }
    }
#endif
