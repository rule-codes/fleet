#if Command
    import Fleet
    import Fleet_Fork

    extension Fleet.Application.Fork.Eval {
        struct Found: Sendable {
            var measures: [Fleet::Fleet.Fork.Eval.Measure] = []
            var unmeasured: [Fleet::Fleet.Fork.Eval.Unmeasured] = []
            var absent: Swift.String? = nil
        }
    }

    extension Fleet.Application.Fork.Eval.Found {
        typealias Outcome = Swift.Result<Fleet::Fleet.Fork.Eval.Amounts, Fleet::Fleet.Error>

        init(_ outcomes: [(suite: Swift.String, before: Outcome, after: Outcome)]) {
            self.init()
            var before: [Swift.String: Fleet::Fleet.Fork.Eval.Amounts] = [:]
            var after: [Swift.String: Fleet::Fleet.Fork.Eval.Amounts] = [:]
            for outcome in outcomes {
                switch (outcome.before, outcome.after) {
                case (.success(let first), .success(let last)): (before[outcome.suite], after[outcome.suite]) = (first, last)
                case (.failure(let error), _): unmeasured.append(.init(suite: outcome.suite, reason: "in the original: \(error)"))
                case (_, .failure(let error)): unmeasured.append(.init(suite: outcome.suite, reason: "in the fork: \(error)"))
                }
            }
            measures = Fleet::Fleet.Fork.Eval.Measure.all(before: before, after: after)
            let measured = Swift.Set(measures.map(\.suite))
            unmeasured += before.keys.sorted().filter { !measured.contains($0) }.map { suite in
                .init(suite: suite, reason: "no count of it stands above that of a run of nothing on both sides")
            }
        }

        func reason(under load: Fleet::Fleet.Fork.Eval.Load) -> Fleet::Fleet.Fork.Eval.Unmeasured? {
            guard measures.isEmpty, unmeasured.isEmpty else { return nil }
            return .init(suite: load.said, reason: absent ?? "it gave no measure and no reason")
        }

        mutating func add(_ other: Self) {
            measures += other.measures
            unmeasured += other.unmeasured
        }
    }
#endif
