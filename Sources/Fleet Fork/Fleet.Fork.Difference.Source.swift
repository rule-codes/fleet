#if Command
    internal import Fleet

    extension Fleet.Fork.Difference {
        package enum Source: Swift.Sendable, Swift.Hashable {
            case readme
            case inventory
        }
    }

    extension Fleet.Fork.Difference.Source {
        var name: Swift.String {
            switch self {
            case .readme: "the README"
            case .inventory: "the inventory"
            }
        }
    }
#endif
