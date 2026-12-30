#if Command
    package import Fleet

    extension Fleet.Standard {
        package typealias Tagged = (id: Swift.String, tags: [Swift.String])
    }

    extension Fleet.Standard {
        package static func document(of repository: Swift.String) -> Swift.String? {
            Text.match(repository[...], /ietf-rfc-([1-9]\d*)/).map { "RFC \($0.1)" }
        }

        package static func isTagged(_ source: Swift.String) -> Swift.Bool {
            source.contains("@Tag") && source.contains(/@Tag\s+static\s+var\s+`(?:section|rule|sentence) [^`\s]+`/)
        }

        package init(document: Swift.String, tests: [Tagged], excludes: [Fleet.Inventory.Row.Exclusion]) {
            var clauses: [Clause.ID] = []
            var shown: [Clause.ID: Swift.Set<Swift.String>] = [:]
            for test in tests {
                for clause in test.tags.compactMap(Clause.ID.init) {
                    if shown[clause] == nil { clauses.append(clause) }
                    shown[clause, default: []].insert(test.id)
                }
            }
            var entries: [Swift.Set<Swift.String>] = []
            var shared: [Swift.Set<Swift.String>: [Clause.ID]] = [:]
            for clause in clauses {
                guard let tests = shown[clause] else { continue }
                if shared[tests] == nil { entries.append(tests) }
                shared[tests, default: []].append(clause)
            }
            self.init(
                document: document,
                shown: entries.map { .init(clauses: shared[$0] ?? [], code: nil, tests: $0.sorted()) },
                omissions: Self.omissions(excludes)
            )
        }

        package static func omissions(_ excludes: [Fleet.Inventory.Row.Exclusion]) -> [Omission] {
            excludes.map { exclusion in
                .init(
                    clauses: exclusion.what.compactMap(Clause.ID.init),
                    reason: exclusion.reason,
                    detail: exclusion.detail,
                    words: exclusion.what.filter { Clause.ID($0) == nil }
                )
            }
        }
    }
#endif
