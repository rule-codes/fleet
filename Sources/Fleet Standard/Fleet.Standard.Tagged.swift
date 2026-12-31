#if Command
    package import Fleet

    extension Fleet.Standard {
        package typealias Tagged = (id: Swift.String, tags: [Swift.String])
    }

    extension Fleet.Standard {
        package static func document(of repository: Fleet.Repository.Slug) -> Swift.String? {
            Text.match(repository.name[...], /ietf-rfc-([1-9]\d*)/).map { "RFC \($0.1)" }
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
            var entries: [(tests: Swift.Set<Swift.String>, clauses: [Clause.ID])] = []
            for tests in clauses.compactMap({ shown[$0] }) where !entries.contains(where: { $0.tests == tests }) {
                entries.append((tests, clauses.filter { shown[$0] == tests }))
            }
            self.init(
                document: document,
                shown: entries.map { .init(clauses: $0.clauses, code: nil, tests: $0.tests.sorted()) },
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
