#if Command
    package import Git
    package import Fleet

    extension Fleet.Counted {
        package struct Baseline: Hashable {
            package var commit: Git::Git.Object.ID?
            package var counts: [Call: Swift.Int]
            package var reasons: [Call: Swift.String]
            package var unavailable: Swift.String?

            package init(
                commit: Git::Git.Object.ID?,
                counts: [Call: Swift.Int] = [:],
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
        package func original(of call: Call) -> Fleet.Counted.Original {
            if let unavailable { return .uncounted(unavailable) }
            for call in [call, call.unqualified] {
                if let count = counts[call] { return .counted(count) }
                if let reason = reasons[call] { return .uncounted(reason) }
            }
            return .lacks
        }

        package func aliased() -> Self {
            let order = { (lhs: Call, rhs: Call) in (lhs.target, lhs.call) < (rhs.target, rhs.call) }
            var result = self
            for call in Swift.Set(counts.keys).union(reasons.keys).sorted(by: order) {
                let plain = call.unqualified
                guard result.counts[plain] == nil, result.reasons[plain] == nil else { continue }
                result.counts[plain] = counts[call]
                result.reasons[plain] = reasons[call]
            }
            return result
        }
    }
#endif
