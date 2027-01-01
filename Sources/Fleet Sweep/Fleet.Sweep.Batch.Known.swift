#if Command
    import Fleet
    package import Sweep

    extension Fleet.Sweep.Batch {
        struct Known {
            var results: [Place: Sweep::Sweep.Result?] = [:]
        }
    }

    extension Fleet.Sweep.Batch.Known {
        mutating func take(_ found: [Sweep::Sweep.Result], on platform: Swift.String, with count: Swift.Int, of rows: [Fleet.Repository.Slug]) {
            let held = Swift.Dictionary(found.map { (Fleet.Repository.Slug(owner: $0.owner, name: $0.name), $0) }) { _, last in last }
            for row in rows { results[.init(row: row, platform: platform, count: count)] = .some(held[row]) }
        }

        func result(of row: Fleet.Repository.Slug, on platform: Swift.String, within counts: Swift.ClosedRange<Swift.Int>) -> Sweep::Sweep.Result?? {
            for count in counts {
                if let found = results[.init(row: row, platform: platform, count: count)] { return .some(found) }
            }
            return .none
        }
    }
#endif
