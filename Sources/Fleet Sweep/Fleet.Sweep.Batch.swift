#if Command
    package import Fleet
    import JSON
    package import NIST_FIPS_180
    package import Sweep
    import Time

    extension Fleet.Sweep {
        package struct Batch: Swift.Sendable, Swift.Equatable {
            package let changes: [Change]

            package init(_ changes: [Change]) throws(Fleet.Error) {
                guard !changes.isEmpty, changes.allSatisfy({ !$0.moves.isEmpty }) else { throw .configuration("a group of changes names no repository") }
                self.changes = Self.joined(changes).enumerated().sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }.map(\.element)
            }
        }
    }

    extension Fleet.Sweep.Batch {
        package init(json text: Swift.String) throws(Fleet.Error) {
            let document: JSON
            do throws(JSON.Error) { document = try JSON.parse(text) } catch { throw .configuration("the group of changes is not JSON: \(error)") }
            var changes: [Change] = []
            for change in document["changes"].array ?? [] { changes.append(try Change(json: change)) }
            try self.init(changes)
        }

        package init(from before: Sweep::Sweep.List, to after: Sweep::Sweep.List) throws(Fleet.Error) {
            let moves = try before.changes(to: after).map { Move(repository: $0.before.slug, before: $0.before.commit, after: $0.after.commit, at: .init(secondsSinceUnixEpoch: 0)) }
            try self.init([.init(moves: moves, dependents: Swift.Set(before.rows))])
        }

        package var text: Swift.String {
            "{\"changes\":[\n" + changes.map { $0.json.serialize() }.joined(separator: ",\n") + "\n]}\n"
        }

        package static func file(_ before: NIST.FIPS.`180`.Digest, _ after: NIST.FIPS.`180`.Digest) -> Swift.String {
            "groups/\(before.hex)-\(after.hex).json"
        }

        private static func joined(_ changes: [Change]) -> [Change] {
            var joined: [Change] = []
            for change in changes {
                let moves = Swift.Set(change.moves)
                let same = joined.filter { !moves.isDisjoint(with: $0.moves) }
                joined.removeAll { !moves.isDisjoint(with: $0.moves) }
                joined.append((same + [change]).dropFirst().reduce((same + [change])[0]) { $0.joined(with: $1) })
            }
            return joined
        }

        package func list(from before: Sweep::Sweep.List, with count: Swift.Int, measuring rows: Swift.Set<Swift.String>) throws(Fleet.Error) -> Sweep::Sweep.List {
            var newest: [Swift.String: Move] = [:]
            for move in changes.prefix(count).flatMap(\.moves) {
                if let held = newest[move.repository.name], move.at < held.at { continue }
                newest[move.repository.name] = move
            }
            return try .init(
                listing: before.entries.map { entry in
                    guard entry.role != .package else { return entry }
                    let name = entry.slug.name
                    let role: Sweep::Sweep.List.Role = entry.role == .row && !rows.contains(name) ? .outside : entry.role
                    return .init(name: entry.name, commit: newest[name]?.after ?? entry.commit, role: role, version: entry.version)
                }
            )
        }
    }

    extension Fleet.Sweep.Batch {
        package func judged(
            from before: Sweep::Sweep.List,
            on platforms: [Swift.String],
            reading: (NIST.FIPS.`180`.Digest) throws(Fleet.Error) -> [Swift.String: [Sweep::Sweep.Result]]
        ) throws(Fleet.Error) -> Verdict {
            let rows = before.entries.filter { $0.role == .row }.map(\.slug)
            let whole = Swift.Set(rows.map(\.name))
            var reaching: [Swift.String: [Swift.Int]] = [:]
            for (index, change) in changes.enumerated() {
                for name in change.dependents.union(change.moves.map(\.repository.name)) { reaching[name, default: []].append(index) }
            }
            let trials = rows.flatMap { row in
                platforms.map { Trial(row: row, platform: $0, changes: reaching[row.name] ?? [], count: changes.count) }
            }
            var known = Known()
            for (count, list) in [(0, before), (changes.count, try list(from: before, with: changes.count, measuring: whole))] {
                for (platform, results) in try reading(list.digest) { known.take(results, on: platform, with: count, of: rows) }
            }
            while true {
                var wanting: [(trial: Trial, count: Swift.Int, within: Swift.ClosedRange<Swift.Int>)] = []
                for trial in trials {
                    if case .wants(let count, let within) = trial.reading(known, said: said) { wanting.append((trial, count, within)) }
                }
                guard let count = (wanting.first { $0.count == 0 } ?? wanting.first)?.count else {
                    return .init(comparisons: comparisons(of: trials, known), next: nil, platforms: [])
                }
                let measured = wanting.filter { each in
                    let position = each.trial.position(with: count)
                    return count == 0 ? each.count == 0 : each.within.lowerBound < position && position < each.within.upperBound
                }.map(\.trial.row)
                let list = try list(from: before, with: count, measuring: Swift.Set(measured.map(\.name)))
                let found = try reading(list.digest)
                let lacking = platforms.filter { found[$0] == nil }
                guard lacking.isEmpty else { return .init(comparisons: comparisons(of: trials, known), next: list, platforms: lacking) }
                for (platform, results) in found { known.take(results, on: platform, with: count, of: measured) }
            }
        }

        private func said(_ index: Swift.Int) -> Swift.String { changes[index].said }

        private func comparisons(of trials: [Trial], _ known: Known) -> [Sweep::Sweep.Comparison] {
            let sought = "it fails with the changes measured together, and the one that breaks it is looked for"
            let worst: [Sweep::Sweep.Comparison.Outcome] = [.broken, .red, .unchecked, .passed]
            var found: [[Fleet.Repository.Slug: Sweep::Sweep.Comparison.Dependent]] = changes.map { _ in [:] }
            for trial in trials {
                let dependents =
                    switch trial.reading(known, said: said) {
                    case .settled(let dependents): dependents

                    case .wants:
                        trial.changes.map { _ in
                            Trial.Dependent(name: trial.row.name, owner: trial.row.owner, outcome: .unchecked, reason: "\(trial.platform): \(sought)")
                        }
                    }
                for (index, dependent) in zip(trial.changes, dependents) {
                    let held = found[index][trial.row]
                    found[index][trial.row] = worst.first { $0 == held?.outcome || $0 == dependent.outcome } == held?.outcome ? held : dependent
                }
            }
            let rows = Swift.Set(trials.map(\.row)).sorted { ($0.name, $0.owner) < ($1.name, $1.owner) }
            return zip(changes, found).flatMap { change, found in
                let dependents = rows.filter { change.dependents.contains($0.name) }.map { row -> Trial.Dependent in
                    found[row] ?? .init(name: row.name, owner: row.owner, outcome: .unchecked, reason: "no platform of it was measured")
                }
                return change.moves.map {
                    Sweep::Sweep.Comparison(name: $0.repository.name, owner: $0.repository.owner, before: $0.before, after: $0.after, dependents: dependents)
                }
            }
        }
    }
#endif
