#if Command
    internal import Test
    internal import Test_Apple_Stream
    import Product_Macro
    package import Fleet

    extension Fleet.Limits {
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

    extension Fleet.Limits {
        package static let tests: Swift.Duration = .seconds(30 * 60)
    }

    extension Fleet.Limits.Run {
        package var lines: [Swift.String] {
            guard code != 0 || isLate else { return [] }
            let halted = programs.filter(\.stream.isUnended)
            let cases = Self.cases(in: log)
            guard !isLate else {
                let tests = halted.flatMap { $0.stream.unended.map(Self.spelled) } + cases
                let start = "the tests did not end within \(limit.attoseconds / 1_000_000_000_000_000_000) s, so they were stopped"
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

        private static func spelled(_ test: Test::Test.Apple.Stream.Function) -> Swift.String {
            test.place.map { "\(test.name) (\($0))" } ?? test.name
        }

        package static func signals(in log: Swift.String) -> [Swift.Int] {
            let signals = log.split(whereSeparator: \.isNewline).compactMap { line in
                text(after: "unexpected signal code ", in: line).flatMap { Swift.Int($0.prefix { $0.isASCII && $0.isNumber }) }
            }
            return Swift.Set(signals).sorted()
        }

        package static func cases(in log: Swift.String) -> [Swift.String] {
            var open: [Swift.String] = []
            for line in log.split(whereSeparator: \.isNewline) {
                let parts = text(after: "Test Case '", in: line)?.split(separator: "'", maxSplits: 1) ?? []
                guard parts.count == 2 else { continue }
                let name = Swift.String(parts[0])
                switch parts[1].split(separator: " ").first {
                case "started": open.append(name)
                case "passed", "failed", "skipped": open.removeAll { $0 == name }
                default: continue
                }
            }
            return open
        }

        private static func text(after mark: Swift.String, in line: Swift.Substring) -> Swift.Substring? {
            guard let found = line.firstRange(of: mark) else { return nil }
            return line[found.upperBound...]
        }
    }
#endif
