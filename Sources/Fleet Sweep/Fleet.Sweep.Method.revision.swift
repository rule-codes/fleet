#if Command
    internal import Fleet

    extension Fleet.Sweep.Method {
        package var revision: Swift.Int {
            switch self {
            case .tests: 3
            case .package: 3
            case .allocations: 5
            case .validate: 1
            case .hops: 2
            case .hidden: 3
            case .secrets: 1
            case .traps: 1
            case .waivers: 1
            case .break: 1
            case .interface: 1
            case .readme: 1
            case .coverage: 1
            case .conformances: 2
            case .laws: 1
            case .standard: 1
            }
        }
    }
#endif
