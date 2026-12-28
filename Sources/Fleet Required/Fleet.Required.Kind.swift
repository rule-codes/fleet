#if Command
    internal import Fleet

    extension Fleet.Required {
        package enum Kind: Hashable, Sendable, CaseIterable {
            case example
            case law
            case trip
            case refusal
            case snapshot
        }
    }

    extension Fleet.Required.Kind {
        package var spelled: Swift.String {
            switch self {
            case .example: "example"
            case .law: "law"
            case .trip: "round trip"
            case .refusal: "refusal"
            case .snapshot: "snapshot"
            }
        }
    }
#endif
