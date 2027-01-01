#if Command
    import Fleet
    import Fleet_Fork
    import Sweep

    extension Fleet.Application.Sweep {
        static func excused(
            _ unpassed: [Sweep::Sweep.Unpassed],
            exit code: some Swift.BinaryInteger,
            log: Swift.String,
            of checkout: Swift.String,
            stating differences: [Swift.String],
            on platform: Swift.String
        ) -> [Swift.String] {
            let failed = unpassed.filter { $0.outcome == .failed }.map(\.test)
            guard let platform = Fleet::Fleet.Fork.Difference.Platform(sweep: platform),
                Fleet.Application.Fork.accepted(of: checkout, stating: differences).excuses(failed, exit: code, log: log, on: platform)
            else { return [] }
            return failed
        }

        static func excusing(_ tests: [Swift.String]) -> Swift.String {
            "its tests pass but those its README lists as a difference: \(tests.joined(separator: ", "))"
        }
    }
#endif
