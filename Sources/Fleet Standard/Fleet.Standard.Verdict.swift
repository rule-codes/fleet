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

        package init(_ standard: Fleet.Standard, text: Swift.String?, evidence: Fleet.Standard.Evidence) {
            let clauses = standard.clauses(in: text)
            var findings: [Fleet.Standard.Finding] = clauses.isEmpty ? [.empty(standard.document)] : []
            if !standard.list.isEmpty, clauses != standard.list { findings.append(.handmade(standard.document)) }
            let known = Swift.Set(clauses.map(\.id))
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
            for entry in standard.omissions {
                for id in entry.clauses {
                    if let finding = Self.finding(entry, id, evidence) {
                        findings.append(finding)
                    } else if let reason = entry.known, known.contains(id) {
                        omitted[reason, default: []].append(id)
                    }
                }
            }
            self.init(
                clauses: clauses.count,
                shown: shown.intersection(known).count,
                omitted: omitted.mapValues(\.count),
                findings: findings + clauses.filter { !stated.contains($0.id) }.map(Fleet.Standard.Finding.open)
            )
        }

        private static func finding(
            _ entry: Fleet.Standard.Omission,
            _ id: Fleet.Standard.Clause.ID,
            _ evidence: Fleet.Standard.Evidence
        ) -> Fleet.Standard.Finding? {
            guard let reason = entry.known else { return .unreasoned(id, reason: entry.reason) }
            guard entry.isExplained else { return .unexplained(id, reason: reason) }
            return entry.issue.flatMap { evidence.closed.contains($0) ? .closed(id, issue: $0) : nil }
        }

        private static func findings(_ entry: Fleet.Standard.Shown, _ evidence: Fleet.Standard.Evidence) -> [Fleet.Standard.Finding] {
            guard let id = entry.clauses.first else { return [] }
            var findings: [Fleet.Standard.Finding] = []
            if entry.code?.isEmpty == true { findings += entry.clauses.map { .codeless($0) } }
            if entry.tests.isEmpty { findings += entry.clauses.map { .testless($0) } }
            let tests = entry.tests.compactMap { test -> Fleet.Standard.Finding? in
                let named = evidence.named(test)
                guard let only = named.first else { return .untested(test, clause: id) }
                guard named.count == 1 else { return .ambiguous(test, clause: id) }
                return evidence.passed.contains(only) ? nil : .unpassed(test, clause: id)
            }
            let isMeasured = tests.isEmpty && !entry.tests.isEmpty
            if entry.code == nil, isMeasured, !evidence.isReached(by: entry) { findings += entry.clauses.map { .unreached($0) } }
            let code = (entry.code ?? []).compactMap { code -> Fleet.Standard.Finding? in
                guard evidence.isDeclared(code) else { return .undeclared(code, clause: id) }
                return isMeasured && !evidence.isRun(code, by: entry) ? .unrun(code, clause: id) : nil
            }
            return findings + tests + code
        }
    }
#endif
