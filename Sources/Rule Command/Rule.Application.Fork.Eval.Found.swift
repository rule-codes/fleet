#if Command
    import Rule
    import Rule_Fork

    extension Rule.Application.Fork.Eval {
        struct Found: Sendable {
            var measures: [Rule::Rule.Fork.Eval.Measure] = []
            var unmeasured: [Rule::Rule.Fork.Eval.Unmeasured] = []
            var absent: Swift.String? = nil
        }
    }

    extension Rule.Application.Fork.Eval.Found {
        typealias Outcome = Swift.Result<Rule::Rule.Fork.Eval.Amounts, Rule::Rule.Error>

        init(_ outcomes: [(suite: Swift.String, before: Outcome, after: Outcome)]) {
            self.init()
            var before: [Swift.String: Rule::Rule.Fork.Eval.Amounts] = [:]
            var after: [Swift.String: Rule::Rule.Fork.Eval.Amounts] = [:]
            for outcome in outcomes {
                switch (outcome.before, outcome.after) {
                case (.success(let first), .success(let last)): (before[outcome.suite], after[outcome.suite]) = (first, last)
                case (.failure(let error), _): unmeasured.append(.init(suite: outcome.suite, reason: "in the original: \(error)"))
                case (_, .failure(let error)): unmeasured.append(.init(suite: outcome.suite, reason: "in the fork: \(error)"))
                }
            }
            measures = Rule::Rule.Fork.Eval.Measure.all(before: before, after: after)
            let measured = Swift.Set(measures.map(\.suite))
            unmeasured += before.keys.sorted().filter { !measured.contains($0) }.map { suite in
                .init(suite: suite, reason: "no count of it stands above that of a run of nothing on both sides")
            }
        }

        func reason(under load: Rule::Rule.Fork.Eval.Load) -> Rule::Rule.Fork.Eval.Unmeasured? {
            guard measures.isEmpty, unmeasured.isEmpty else { return nil }
            return .init(suite: load.said, reason: absent ?? "it gave no measure and no reason")
        }

        mutating func add(_ other: Self) {
            measures += other.measures
            unmeasured += other.unmeasured
        }
    }
#endif
