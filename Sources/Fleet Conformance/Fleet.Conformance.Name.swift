#if Command
    internal import Fleet

    extension Fleet.Conformance {
        package enum Name: Sendable, Hashable, CaseIterable {
            case sendable
            case equatable
            case hashable
        }
    }

    extension Fleet.Conformance.Name {
        package var spelled: Swift.String {
            switch self {
            case .sendable: "Sendable"
            case .equatable: "Equatable"
            case .hashable: "Hashable"
            }
        }

        var declaring: Swift.Set<Swift.String> {
            switch self {
            case .sendable: ["Sendable"]
            case .equatable: ["Equatable", "Hashable", "Comparable", "Strideable"]
            case .hashable: ["Hashable"]
            }
        }
    }
#endif
