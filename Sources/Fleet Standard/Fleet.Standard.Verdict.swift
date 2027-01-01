#if Command
    internal import Cardinal
    internal import Product_Macro
    package import Fleet

    extension Fleet.Standard {
        @Memberwise
        package struct Verdict: Hashable {
            package let clauses: Swift.Int
            package let shown: Swift.Int
            package let omitted: [Reason: Swift.Int]
            package let findings: [Finding]
        }
    }

    extension Fleet.Standard.Verdict {
        package var isGreen: Swift.Bool { findings.isEmpty }

        package var later: Swift.Int { omitted[.later] ?? 0 }

        package var leftOut: Swift.Int {
            let left = omitted.filter { $0.key != .later }.values
            return Swift.Int(clamping: left.reduce(Cardinal.zero) { $0.add.saturating(Cardinal(UInt(clamping: $1))) }.underlying)
        }

        package init(_ standard: Fleet.Standard, text: Swift.String, evidence: Fleet.Standard.Evidence) {
            let contents = standard.contents(of: text)
            let clauses = contents.clauses
            var findings: [Fleet.Standard.Finding] = clauses.isEmpty ? [.empty(standard.document)] : []
            let known = Swift.Set(clauses.map(\.id) + contents.chapters.map { .chapter($0) })
            var stated: Swift.Set<Fleet.Standard.Clause.ID> = []
            for id in standard.shown.flatMap(\.clauses) + standard.omissions.flatMap(\.clauses) {
                if !known.contains(id) { findings.append(.unknown(id)) }
                if !stated.insert(id).inserted { findings.append(.repeated(id)) }
            }
            var shown: Swift.Set<Fleet.Standard.Clause.ID> = []
            for entry in standard.shown {
                let found = Self.findings(entry, evidence)
                if found.isEmpty { shown.formUnion(entry.clauses) }
                findings += found
            }
            var omitted: [Fleet.Standard.Reason: [Fleet.Standard.Clause.ID]] = [:]
            var chapters: [Swift.String: Fleet.Standard.Reason] = [:]
            for entry in standard.omissions {
                for id in entry.clauses {
                    if let finding = Self.finding(entry, id, evidence) {
                        findings.append(finding)
                    } else if let reason = entry.known, known.contains(id) {
                        if case .chapter(let anchor) = id { chapters[anchor] = reason } else { omitted[reason, default: []].append(id) }
                    }
                }
            }
            var used: Swift.Set<Fleet.Standard.Clause.ID> = []
            var open: [Fleet.Standard.Finding] = []
            for clause in clauses where !stated.contains(clause.id) {
                let around = clause.chapters.compactMap { path in path.last { stated.contains(.chapter($0)) } }
                guard let first = around.first, around.count == clause.chapters.count else {
                    open.append(.open(clause))
                    continue
                }
                used.formUnion(around.map { .chapter($0) })
                if let reason = chapters[first] { omitted[reason, default: []].append(clause.id) }
            }
            let idle = stated.filter { $0.isChapter && known.contains($0) && !used.contains($0) }.sorted { $0.description < $1.description }
            self.init(
                clauses: clauses.count,
                shown: shown.intersection(known).count,
                omitted: omitted.mapValues(\.count),
                findings: findings + idle.map(Fleet.Standard.Finding.idle) + open
            )
        }

        private static func finding(
            _ entry: Fleet.Standard.Omission,
            _ id: Fleet.Standard.Clause.ID,
            _ evidence: Fleet.Standard.Evidence
        ) -> Fleet.Standard.Finding? {
            guard let reason = entry.known, reason.fits(id) else { return .unreasoned(id, reason: entry.reason) }
            guard entry.isExplained else { return .unexplained(id, reason: reason) }
            return entry.issue.flatMap { evidence.closed.contains($0) ? .closed(id, issue: $0) : nil }
        }

        private static func findings(_ entry: Fleet.Standard.Shown, _ evidence: Fleet.Standard.Evidence) -> [Fleet.Standard.Finding] {
            guard let id = entry.clauses.first else { return [] }
            let unpassed = entry.tests.filter { !evidence.passed.contains($0) }.map { Fleet.Standard.Finding.unpassed($0, clause: id) }
            guard unpassed.isEmpty else { return unpassed }
            return evidence.isReached(by: entry) ? [] : entry.clauses.map { .unreached($0) }
        }
    }
#endif
