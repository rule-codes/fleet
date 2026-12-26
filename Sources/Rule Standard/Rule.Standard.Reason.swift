#if Command
    internal import Rule

    extension Rule.Standard {
        package enum Reason: Swift.String, Hashable, CaseIterable {
            case obsolete
            case elsewhere = "another package"
            case advice
            case later = "not done yet"
        }
    }

    extension Rule.Standard.Reason {
        package var spelled: Swift.String { rawValue }

        package var asks: Swift.String {
            switch self {
            case .obsolete, .advice: "why"
            case .elsewhere: "package"
            case .later: "issue"
            }
        }
    }
#endif
