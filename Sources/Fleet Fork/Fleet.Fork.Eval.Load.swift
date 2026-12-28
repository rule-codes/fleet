#if Command
    internal import Fleet

    extension Fleet.Fork.Eval {
        package enum Load: Swift.String, Swift.Sendable, Swift.Hashable, Swift.CaseIterable {
            case benchmarks
            case package
            case tests
        }
    }

    extension Fleet.Fork.Eval.Load {
        package var said: Swift.String {
            switch self {
            case .benchmarks: "the original's own benchmarks"
            case .package: "the fork's own load"
            case .tests: "the original's tests, a weak load"
            }
        }
    }
#endif
