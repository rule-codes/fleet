#if Command
    package import Git
    package import Fleet

    extension Fleet.Counted {
        package struct Baseline: Hashable, Sendable {
            package var commit: Git::Git.Object.ID?
            package var counts: [Call: Count]
            package var reasons: [Call: Swift.String]
            package var unavailable: Swift.String?

            package init(
                commit: Git::Git.Object.ID?,
                counts: [Call: Count] = [:],
                reasons: [Call: Swift.String] = [:],
                unavailable: Swift.String? = nil
            ) {
                self.commit = commit
                self.counts = counts
                self.reasons = reasons
                self.unavailable = unavailable
            }
        }
    }

    extension Fleet.Counted.Baseline {
        package func original(of call: Call, alone: Swift.Set<Swift.String>, on values: Swift.String) -> Fleet.Counted.Original {
            if let unavailable { return .uncounted(unavailable) }
            guard let same = same(as: call, alone: alone),
                let answer = counts[same].map({ $0.values == values ? Fleet.Counted.Original.counted($0.count) : .uncounted(Self.elsewhere) })
                    ?? reasons[same].map(Fleet.Counted.Original.uncounted)
            else { return alone.contains(call.labels) ? .lacks : .lacksOverload(call.call) }
            return answer
        }

        package static let elsewhere = "it could not be called there on the same values"

        package func same(as call: Call, alone: Swift.Set<Swift.String>) -> Call? {
            if counts[call] != nil || reasons[call] != nil { return call }
            let order = { (lhs: Call, rhs: Call) in (lhs.target, lhs.call) < (rhs.target, rhs.call) }
            let named = Swift.Set(counts.keys).union(reasons.keys).filter { $0.target == call.target && $0.unqualified.labels == call.unqualified.labels }
            if let same = named.filter({ $0.unqualified.call == call.unqualified.call }).sorted(by: order).first { return same }
            let signed = named.filter { $0.unqualified.signature == call.unqualified.signature }
            if signed.count == 1, alone.contains(call.signature) { return signed.first }
            return named.count == 1 && alone.contains(call.labels) ? named.first : nil
        }
    }
#endif
