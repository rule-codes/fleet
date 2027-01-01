#if Command
    internal import Fleet

    extension Fleet.Standard {
        package enum Reason: Swift.String, Hashable, CaseIterable {
            case obsolete
            case elsewhere = "another package"
            case advice
            case later = "not done yet"
        }
    }

    extension Fleet.Standard.Reason {
        package var spelled: Swift.String { rawValue }
    }
#endif
