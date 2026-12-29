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
        package func original(of call: Call, alone isAlone: Swift.Bool, on values: Swift.String) -> Fleet.Counted.Original {
            if let unavailable { return .uncounted(unavailable) }
            guard let same = same(as: call, alone: isAlone) else { return isAlone ? .lacks : .lacksOverload(call.call) }
            if let found = counts[same] {
                return found.values == values ? .counted(found.count) : .uncounted(Self.elsewhere)
            }
            return .uncounted(reasons[same] ?? Fleet.Counted.Refusal.unprinted)
        }

        package static let elsewhere = "it could not be called there on the same values"

        package func same(as call: Call, alone isAlone: Swift.Bool) -> Call? {
            if counts[call] != nil || reasons[call] != nil { return call }
            let order = { (lhs: Call, rhs: Call) in (lhs.target, lhs.call) < (rhs.target, rhs.call) }
            let named = Swift.Set(counts.keys).union(reasons.keys).filter { $0.target == call.target && $0.unqualified.labels == call.unqualified.labels }
            if let same = named.filter({ $0.unqualified.call == call.unqualified.call }).sorted(by: order).first { return same }
            return isAlone && named.count == 1 ? named.first : nil
        }
    }
#endif
