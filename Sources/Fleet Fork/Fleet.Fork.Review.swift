#if Command
    package import Fleet

    extension Fleet.Fork {
        package struct Review<Gap: Swift.Sendable & Swift.Hashable>: Swift.Sendable, Swift.Hashable {
            package var accepted: [Gap]
            package var unlisted: [Gap]
            package var stale: [Difference]

            package init(accepted: [Gap] = [], unlisted: [Gap] = [], stale: [Difference] = []) {
                self.accepted = accepted
                self.unlisted = unlisted
                self.stale = stale
            }
        }
    }

    extension Fleet.Fork.Review {
        package init(
            gaps: [Gap],
            differences: [Fleet.Fork.Difference],
            kind: (Gap) -> Fleet.Fork.Difference.Kind,
            subjects: (Gap) -> [Swift.String]?
        ) {
            self.init()
            var used: Swift.Set<Fleet.Fork.Difference> = []
            let byKind = Dictionary(grouping: differences) { $0.kind }
            let bySubject = byKind.mapValues { Dictionary(grouping: $0, by: \.subject) }
            for gap in gaps {
                let listed: [Fleet.Fork.Difference] =
                    if let names = subjects(gap) {
                        names.flatMap { bySubject[kind(gap)]?[$0] ?? [] }
                    } else {
                        byKind[kind(gap)] ?? []
                    }
                if listed.isEmpty {
                    unlisted.append(gap)
                } else {
                    accepted.append(gap)
                    used.formUnion(listed)
                }
            }
            stale = differences.filter { !used.contains($0) }
        }
    }
#endif
