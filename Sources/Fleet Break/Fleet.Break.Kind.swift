#if Command
    package import Fleet

    extension Fleet.Break {
        package enum Kind: Swift.Int, Sendable, Hashable, Comparable {
            case comparison
            case condition
            case result
            case call
            case body
        }
    }

    extension Fleet.Break.Kind {
        package static func < (lhs: Fleet.Break.Kind, rhs: Fleet.Break.Kind) -> Swift.Bool { lhs.rawValue < rhs.rawValue }

        package var spelled: Swift.String {
            switch self {
            case .comparison: "comparison"
            case .condition: "condition"
            case .result: "result"
            case .call: "call"
            case .body: "body"
            }
        }
    }
#endif
