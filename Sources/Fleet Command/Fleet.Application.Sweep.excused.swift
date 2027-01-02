#if Command
    import Fleet
    import Fleet_Fork
    import Sweep

    extension Fleet.Application.Sweep {
        static func excused(
            _ unpassed: [Sweep::Sweep.Unpassed],
            apart isWhole: Swift.Bool?,
            exit code: some Swift.BinaryInteger,
            log: Swift.String,
            stating differences: [Swift.String],
            on platform: Swift.String
        ) -> [Swift.String] {
            let failed = unpassed.filter { $0.outcome == .failed }.map(\.test)
            guard let platform = Fleet::Fleet.Fork.Difference.Platform(sweep: platform) else { return [] }
            let accepted = Fleet::Fleet.Fork.Accepted(stated: differences)
            let isExcused =
                switch isWhole {
                case nil: accepted.excuses(failed, exit: code, log: log, on: platform)
                case true?: accepted.lists(failed, on: platform)
                case false?: false
                }
            return isExcused ? failed : []
        }

        static func excusing(_ tests: [Swift.String]) -> Swift.String {
            "its tests pass but those census lists as a difference: \(tests.joined(separator: ", "))"
        }
    }
#endif
