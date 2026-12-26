#if Command
    internal import Product_Macro
    package import Rule

    extension Rule.Standard {
        @Memberwise
        package struct Verdict: Hashable {
            package let clauses: Swift.Int
            package let shown: Swift.Int
            package let omitted: [Reason: Swift.Int]
            package let findings: [Finding]
        }
    }

    extension Rule.Standard.Verdict {
        package var isGreen: Swift.Bool { findings.isEmpty }

        package var later: Swift.Int { omitted[.later] ?? 0 }

        package var leftOut: Swift.Int { omitted.values.reduce(0, +) - later }

        package init(_ standard: Rule.Standard, text: Swift.String?, evidence: Rule.Standard.Evidence) {
            let clauses = standard.clauses(in: text)
            var findings: [Rule.Standard.Finding] = clauses.isEmpty ? [.empty(standard.document)] : []
            if !standard.list.isEmpty, clauses != standard.list { findings.append(.handmade(standard.document)) }
            let known = Swift.Set(clauses.map(\.id))
            var stated: Swift.Set<Rule.Standard.Clause.ID> = []
            for id in standard.shown.flatMap(\.clauses) + standard.omissions.flatMap(\.clauses) {
                if !known.contains(id) { findings.append(.unknown(id)) }
                if !stated.insert(id).inserted { findings.append(.repeated(id)) }
            }
            var shown: Swift.Set<Rule.Standard.Clause.ID> = []
            for entry in standard.shown {
                let found = Self.findings(entry, evidence)
                if found.isEmpty { shown.formUnion(entry.clauses) }
                findings += found
            }
            var omitted: [Rule.Standard.Reason: Swift.Int] = [:]
            for entry in standard.omissions {
                for id in entry.clauses {
                    if let finding = Self.finding(entry, id, evidence) {
                        findings.append(finding)
                    } else if let reason = entry.known, known.contains(id) {
                        omitted[reason, default: 0] += 1
                    }
                }
            }
            self.init(
                clauses: clauses.count,
                shown: shown.intersection(known).count,
                omitted: omitted,
                findings: findings + clauses.filter { !stated.contains($0.id) }.map(Rule.Standard.Finding.open)
            )
        }

        private static func finding(
            _ entry: Rule.Standard.Omission,
            _ id: Rule.Standard.Clause.ID,
            _ evidence: Rule.Standard.Evidence
        ) -> Rule.Standard.Finding? {
            guard let reason = entry.known else { return .unreasoned(id, reason: entry.reason) }
            guard entry.isExplained else { return .unexplained(id, reason: reason) }
            return entry.issue.flatMap { evidence.closed.contains($0) ? .closed(id, issue: $0) : nil }
        }

        private static func findings(_ entry: Rule.Standard.Shown, _ evidence: Rule.Standard.Evidence) -> [Rule.Standard.Finding] {
            guard let id = entry.clauses.first else { return [] }
            var findings: [Rule.Standard.Finding] = []
            if entry.code.isEmpty { findings += entry.clauses.map { .codeless($0) } }
            if entry.tests.isEmpty { findings += entry.clauses.map { .testless($0) } }
            let tests = entry.tests.compactMap { test -> Rule.Standard.Finding? in
                let named = evidence.named(test)
                guard let only = named.first else { return .untested(test, clause: id) }
                guard named.count == 1 else { return .ambiguous(test, clause: id) }
                return evidence.passed.contains(only) ? nil : .unpassed(test, clause: id)
            }
            let isMeasured = tests.isEmpty && !entry.tests.isEmpty
            let code = entry.code.compactMap { code -> Rule.Standard.Finding? in
                guard evidence.isDeclared(code) else { return .undeclared(code, clause: id) }
                return isMeasured && !evidence.isRun(code, by: entry) ? .unrun(code, clause: id) : nil
            }
            return findings + tests + code
        }
    }
#endif
