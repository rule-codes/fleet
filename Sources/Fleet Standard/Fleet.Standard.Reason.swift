#if Command
    package import Fleet

    extension Fleet.Standard {
        package enum Reason: Swift.String, Hashable, CaseIterable {
            case obsolete
            case elsewhere = "another package"
            case advice
            case later = "not done yet"
            case purpose = "on purpose"
        }
    }

    extension Fleet.Standard.Reason {
        package var spelled: Swift.String { rawValue }

        package func fits(_ clause: Fleet.Standard.Clause.ID) -> Swift.Bool { self != .purpose || clause.isChapter }
    }
#endif
