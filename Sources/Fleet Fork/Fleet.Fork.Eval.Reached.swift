#if Command
    package import JSON
    package import Fleet

    extension Fleet.Fork.Eval {
        package struct Reached: Swift.Sendable, Swift.Hashable {
            package var factors: [Swift.String: Swift.Int]

            package init(comparison: JSON, on platform: Swift.String, under load: Fleet.Fork.Eval.Load) {
                factors = [:]
                for row in comparison["measures"].array ?? [] {
                    guard Swift.String(row["platform"]) == platform, Swift.String(row["load"] as JSON?) == load.rawValue,
                        let reached = Swift.Int(row["reached"]),
                        let metric = Fleet.Fork.Eval.Metric(rawValue: Swift.String(row["metric"]))
                    else { continue }
                    factors[Self.key(Swift.String(row["suite"]), metric)] = reached
                }
            }
        }
    }

    extension Fleet.Fork.Eval.Reached {
        static func key(_ suite: Swift.String, _ metric: Fleet.Fork.Eval.Metric) -> Swift.String { "\(metric.rawValue) \(suite)" }

        package func holds(_ suite: Swift.String) -> Swift.Bool { factors[Self.key(suite, .instructions)] != nil }

        package func worse(in measures: [Fleet.Fork.Eval.Measure]) -> [(measure: Fleet.Fork.Eval.Measure, reached: Swift.Int)] {
            measures.compactMap { measure in
                guard measure.metric.judged, let reached = factors[Self.key(measure.suite, measure.metric)] else { return nil }
                let bound = reached / 1_000 * Fleet.Fork.Eval.noise + reached % 1_000 * Fleet.Fork.Eval.noise / 1_000
                return measure.factor > bound ? (measure, reached) : nil
            }
        }
    }
#endif
