#if Command
    import Product_Macro
    package import Rule

    extension Rule.Limits {
        @Memberwise
        package struct Run: Sendable {
            package let code: Swift.Int32
            package let limit: Swift.Duration
            package let isLate: Swift.Bool
            package let programs: [Program]
            package let log: Swift.String
            package let killed: Swift.Int
        }
    }

    extension Rule.Limits {
        package static let tests: Swift.Duration = .seconds(30 * 60)
    }

    extension Rule.Limits.Run {
        package var lines: [Swift.String] {
            guard code != 0 || isLate else { return [] }
            let halted = programs.filter(\.stream.isUnended)
            let cases = Self.cases(in: log)
            guard !isLate else {
                let tests = halted.flatMap { $0.stream.unended.map(Self.spelled) } + cases
                let start = "the tests did not end within \(limit.components.seconds) s, so they were stopped"
                return tests.isEmpty ? ["\(start); no test had begun without ending"] : ["\(start); begun and not ended:"] + tests.map { "  \($0)" }
            }
            let ended = halted.flatMap { program in
                ["the test program \(program.name) ended before its tests did, \(cause); begun and not ended:"]
                    + program.stream.unended.map { "  \(Self.spelled($0))" }
            }
            guard ended.isEmpty, !cases.isEmpty else { return ended }
            return ["a test program ended before its tests did, \(cause); begun and not ended:"] + cases.map { "  \($0)" }
        }

        private var cause: Swift.String {
            let signals = Self.signals(in: log)
            guard signals.isEmpty else { return "by signal \(signals.map(Swift.String.init).joined(separator: " or "))" }
            guard killed == 0 else { return "by signal 9 (SIGKILL): processes the kernel killed for lack of memory during the run: \(killed)" }
            return "without a crash: by an exit of its own, or by signal 9 (SIGKILL), 15 (SIGTERM) or 2 (SIGINT), for which SwiftPM gives no message"
        }

        private static func spelled(_ test: Rule.Limits.Test) -> Swift.String {
            test.place.map { "\(test.name) (\($0))" } ?? test.name
        }

        package static func signals(in log: Swift.String) -> [Swift.Int] {
            Swift.Set(log.matches(of: #/unexpected signal code ([0-9]+)/#).compactMap { Swift.Int($0.1) }).sorted()
        }

        package static func cases(in log: Swift.String) -> [Swift.String] {
            var open: [Swift.String] = []
            for match in log.matches(of: #/Test Case '([^']+)' (started|passed|failed|skipped)/#) {
                let name = Swift.String(match.1)
                if match.2 == "started" { open.append(name) } else { open.removeAll { $0 == name } }
            }
            return open
        }
    }
#endif
