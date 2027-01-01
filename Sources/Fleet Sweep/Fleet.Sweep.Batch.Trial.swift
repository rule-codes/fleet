#if Command
    import Fleet
    import Sweep

    extension Fleet.Sweep.Batch {
        struct Trial {
            let row: Fleet.Repository.Slug
            let platform: Swift.String
            let changes: [Swift.Int]
            let count: Swift.Int
        }
    }

    extension Fleet.Sweep.Batch.Trial {
        typealias Dependent = Sweep::Sweep.Comparison.Dependent

        func reading(_ known: Fleet.Sweep.Batch.Known, said: (Swift.Int) -> Swift.String) -> Reading {
            let last = result(at: changes.count, in: known).flatMap(\.self)
            switch Fleet.Sweep.Batch.Standing(last) {
            case .passes: return .settled(changes.map { _ in dependent(.passed) })
            case .apart: return .settled([])

            case .unproven:
                let why = last.map { "not proven after the change (\($0.state)): \($0.detail)" } ?? "no result after the change"
                return .settled(changes.map { _ in dependent(.unchecked, why) })

            case .fails: break
            }
            guard let first = result(at: 0, in: known) else { return .wants(0, within: 0...0) }
            switch Fleet.Sweep.Batch.Standing(first) {
            case .passes: return search(known, from: first, said: said)
            case .fails: return .settled(changes.map { _ in dependent(.red, first?.detail ?? "") })
            case .unproven, .apart: return .settled(changes.map { _ in compared(first, last) })
            }
        }

        func position(with count: Swift.Int) -> Swift.Int { changes.count { $0 < count } }

        private func search(_ known: Fleet.Sweep.Batch.Known, from first: Sweep::Sweep.Result?, said: (Swift.Int) -> Swift.String) -> Reading {
            var (passing, failing) = (0, changes.count)
            while failing - passing > 1 {
                let middle = passing + (failing - passing) / 2
                guard let found = result(at: middle, in: known) else { return .wants(changes[middle - 1] + 1, within: passing...failing) }
                switch Fleet.Sweep.Batch.Standing(found) {
                case .passes: passing = middle
                case .fails: failing = middle

                case .unproven, .apart:
                    let suspects = changes[passing..<failing].map(said).joined(separator: ", ")
                    let why = "one of these changes breaks it, and the search for which one got no result: \(suspects)"
                    return .settled(changes.indices.map { $0 < passing ? dependent(.passed) : dependent(.unchecked, why) })
                }
            }
            let broken = compared(first, result(at: failing, in: known).flatMap(\.self))
            let already = "broken already by \(said(changes[passing]))"
            return .settled(changes.indices.map { $0 < passing ? dependent(.passed) : $0 == passing ? broken : dependent(.red, already) })
        }

        private func result(at position: Swift.Int, in known: Fleet.Sweep.Batch.Known) -> Sweep::Sweep.Result?? {
            let least = position == 0 ? 0 : changes[position - 1] + 1
            let most = position == changes.count ? count : changes[position]
            return known.result(of: row, on: platform, within: least...most)
        }

        private func compared(_ before: Sweep::Sweep.Result?, _ after: Sweep::Sweep.Result?) -> Dependent {
            .init(name: row.name, owner: row.owner, measured: [.init(platform: platform, before: before, after: after)])
        }

        private func dependent(_ outcome: Sweep::Sweep.Comparison.Outcome, _ reason: Swift.String? = nil) -> Dependent {
            .init(name: row.name, owner: row.owner, outcome: outcome, reason: reason.map { "\(platform): \($0)" })
        }
    }
#endif
