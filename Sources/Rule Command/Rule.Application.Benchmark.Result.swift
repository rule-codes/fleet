#if Command
    import JSON
    import Rule

    extension Rule.Application.Benchmark {
        struct Result: Swift.Sendable {
            let name: Swift.String
            let before: Runs?
            let after: Runs?
            let verdict: Verdict
        }
    }

    extension Rule.Application.Benchmark.Result {
        typealias Round = (before: [[Swift.String: Swift.Double]], after: [[Swift.String: Swift.Double]])

        static func judged(_ rounds: [Round]) -> [Self] {
            let runs = rounds.flatMap { $0.before + $0.after }
            return Swift.Set(runs.flatMap(\.keys)).sorted().map { name in
                func values(_ runs: [[Swift.String: Swift.Double]]) -> [Swift.Double] { runs.compactMap { $0[name] } }
                let verdicts = rounds.map { round -> Rule.Application.Benchmark.Verdict in
                    guard let before = Rule.Application.Benchmark.Runs(values(round.before)), let after = Rule.Application.Benchmark.Runs(values(round.after))
                    else { return .missing }
                    return .init(before: before, after: after)
                }
                return .init(
                    name: name,
                    before: .init(values(rounds.flatMap(\.before))),
                    after: .init(values(rounds.flatMap(\.after))),
                    verdict: .init(rounds: verdicts)
                )
            }
        }

        var line: Swift.String {
            "\(verdict.spelled)\t\(name)\t\(Self.shown(before))\t\(Self.shown(after))\t\(change.map { "\($0 > 0 ? "+" : "")\(Self.rounded($0))%" } ?? "-")"
        }

        var json: JSON {
            func side(_ runs: Rule.Application.Benchmark.Runs?) -> JSON {
                guard let runs else { return .null }
                return .object([("median", .number(runs.median) ?? .null), ("least", .number(runs.least) ?? .null), ("most", .number(runs.most) ?? .null), ("runs", .number(runs.nanoseconds.count))])
            }
            return .object([("benchmark", .string(name)), ("verdict", .string(verdict.spelled)), ("before", side(before)), ("after", side(after))])
        }

        var change: Swift.Double? {
            guard let before, let after, before.median > 0 else { return nil }
            return (after.median / before.median - 1) * 100
        }

        private static func shown(_ runs: Rule.Application.Benchmark.Runs?) -> Swift.String {
            runs.map { "\(rounded($0.median)) ns (\(rounded($0.least))...\(rounded($0.most)))" } ?? "absent"
        }

        private static func rounded(_ value: Swift.Double) -> Swift.Double { (value * 10).rounded() / 10 }
    }
#endif
