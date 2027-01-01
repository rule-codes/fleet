#if Command
    package import Fleet

    extension Fleet.Fork.Eval {
        package struct Unsteady: Swift.Sendable, Swift.Hashable {
            package var suite: Swift.String
            package var metric: Fleet.Fork.Eval.Metric
            package var before: Swift.ClosedRange<Swift.Int>
            package var after: Swift.ClosedRange<Swift.Int>
        }
    }

    extension Fleet.Fork.Eval.Unsteady {
        package init?(_ measure: Fleet.Fork.Eval.Measure, before: [Swift.Int], after: [Swift.Int]) {
            let before = Self.spread(of: measure.before, and: before)
            let after = Self.spread(of: measure.after, and: after)
            let apart = (after.lowerBound - before.lowerBound).magnitude
            func reaches(_ spread: Swift.ClosedRange<Swift.Int>) -> Swift.Bool {
                let width = (spread.upperBound - spread.lowerBound).magnitude
                return width >= apart
                    && Swift.Double(spread.upperBound) * 1_000 > Swift.Double(spread.lowerBound) * Swift.Double(Fleet.Fork.Eval.noise)
            }
            guard reaches(before) || reaches(after) else { return nil }
            self.init(suite: measure.suite, metric: measure.metric, before: before, after: after)
        }

        package static func spread(of first: Swift.Int, and others: [Swift.Int]) -> Swift.ClosedRange<Swift.Int> {
            others.reduce(first...first) { spread, count in
                Swift.min(spread.lowerBound, count)...Swift.max(spread.upperBound, count)
            }
        }

        package var said: Swift.String {
            "\(suite): \(metric.unit) \(after.lowerBound) to \(after.upperBound), \(before.lowerBound) to \(before.upperBound) in the original"
        }

        package var unmeasured: Fleet.Fork.Eval.Unmeasured {
            .init(suite: suite, reason: "not steady: \(said)")
        }
    }
#endif
