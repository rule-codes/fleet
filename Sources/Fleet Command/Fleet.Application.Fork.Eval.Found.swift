#if Command
    import Fleet
    import Fleet_Fork

    extension Fleet.Application.Fork.Eval {
        struct Found: Sendable {
            var measures: [Fleet::Fleet.Fork.Eval.Measure] = []
            var unmeasured: [Fleet::Fleet.Fork.Eval.Unmeasured] = []
            var unsteady: [Fleet::Fleet.Fork.Eval.Unsteady] = []
            var absent: Swift.String? = nil
        }
    }

    extension Fleet.Application.Fork.Eval.Found {
        typealias Outcome = Swift.Result<Fleet::Fleet.Fork.Eval.Amounts, Fleet::Fleet.Error>
        typealias Pair = (suite: Swift.String, before: Outcome, after: Outcome)

        static let recounts = 5

        init(_ outcomes: [Pair]) {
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
            guard measures.isEmpty, unmeasured.isEmpty, unsteady.isEmpty else { return nil }
            return .init(suite: load.said, reason: absent ?? "it gave no measure and no reason")
        }

        mutating func add(_ other: Self) {
            measures += other.measures
            unmeasured += other.unmeasured
            unsteady += other.unsteady
        }

        mutating func recount(reached: Fleet::Fleet.Fork.Eval.Reached, _ again: ([Swift.String]) async -> [Pair]) async {
            func flagged(_ measure: Fleet::Fleet.Fork.Eval.Measure) -> Swift.Bool {
                measure.metric.judged && (measure.factor > Fleet::Fleet.Fork.Eval.noise || !reached.worse(in: [measure]).isEmpty)
            }
            var open = Swift.Set(measures.filter(flagged).map(\.suite))
            guard !open.isEmpty else { return }
            var before: [Swift.String: [Fleet::Fleet.Fork.Eval.Amounts]] = [:]
            var after: [Swift.String: [Fleet::Fleet.Fork.Eval.Amounts]] = [:]
            var failed: [Swift.String: Swift.String] = [:]
            for _ in 0..<Self.recounts where !open.isEmpty {
                for pair in await again(open.sorted()) where open.contains(pair.suite) {
                    switch (pair.before, pair.after) {
                    case (.success(let first), .success(let last)):
                        before[pair.suite, default: []].append(first)
                        after[pair.suite, default: []].append(last)

                    case (.failure(let error), _): failed[pair.suite] = "in the original: \(error)"
                    case (_, .failure(let error)): failed[pair.suite] = "in the fork: \(error)"
                    }
                    if failed[pair.suite] != nil { open.remove(pair.suite) }
                }
            }
            var kept: [Fleet::Fleet.Fork.Eval.Measure] = []
            for measure in measures {
                guard flagged(measure) else {
                    kept.append(measure)
                    continue
                }
                let first = (before[measure.suite] ?? []).compactMap { $0.measured(measure.metric) }
                let last = (after[measure.suite] ?? []).compactMap { $0.measured(measure.metric) }
                guard failed[measure.suite] == nil, first.count == Self.recounts, last.count == Self.recounts else {
                    let reason = failed[measure.suite] ?? "a count of it was missing"
                    unmeasured.append(.init(suite: measure.suite, reason: "its \(measure.metric.unit) stood above once and could not be counted again: \(reason)"))
                    continue
                }
                if let spread = Fleet::Fleet.Fork.Eval.Unsteady(measure, before: first, after: last) {
                    unsteady.append(spread)
                    continue
                }
                var least = measure
                least.before = Swift.min(measure.before, first.min() ?? measure.before)
                least.after = Swift.min(measure.after, last.min() ?? measure.after)
                kept.append(least)
            }
            measures = kept
        }
    }
#endif
