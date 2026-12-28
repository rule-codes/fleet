#if Command
    internal import Fleet

    extension Fleet.Fork.Eval {
        package enum Metric: Swift.String, Swift.Sendable, Swift.Hashable, Swift.CaseIterable {
            case allocations
            case instructions
            case cpu
            case wall
        }
    }

    extension Fleet.Fork.Eval.Metric {
        package var judged: Swift.Bool { self == .allocations || self == .instructions }

        package var unit: Swift.String { judged ? rawValue : "ns of \(rawValue) time" }
    }
#endif
