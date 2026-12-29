#if Command
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Tag {
        struct Table: Swift.Sendable, Swift.Equatable {
            var rows: [Row]
        }
    }

    extension Fleet.Application.Tag.Table {
        init(
            snapshot: [Fleet.Application.Tag.Pin],
            takes: [Swift.String: Swift.Set<Swift.String>],
            reasons: [Swift.String: [Swift.String]]
        ) {
            let closure = Fleet.Application.Tag.Closure(snapshot: snapshot, takes: takes)
            let ready = Swift.Set(closure.rows.filter { (reasons[$0] ?? []).isEmpty })
            let may = closure.settled(among: ready)
            var rows: [Fleet.Application.Tag.Row] = []
            for pin in snapshot.sorted(by: { $0.name < $1.name }) {
                var row = Fleet.Application.Tag.Row(pin: pin, reasons: reasons[pin.name] ?? [])
                if pin.role == .row {
                    row.open = closure.open(of: pin.name)
                    if row.open.isEmpty {
                        row.waits = closure.reach(of: pin.name).filter { closure.roles[$0] == .row && !may.contains($0) }.sorted()
                    }
                }
                rows.append(row)
            }
            self.init(rows: rows)
        }

        static func reasons(
            of snapshot: [Fleet.Application.Tag.Pin],
            results: [Fleet::Fleet.Composition.Result],
            readiness: Fleet.Application.Tag.Readiness,
            manifests: [Swift.String: [Swift.String]]
        ) -> [Swift.String: [Swift.String]] {
            var reasons: [Swift.String: [Swift.String]] = [:]
            let named: [Swift.String: Fleet::Fleet.Composition.Result] = results.reduce(into: [:]) { $0["\($1.name)"] = $1 }
            for pin in snapshot {
                var found: [Swift.String] = []
                if let result = named[pin.name] {
                    if result.state.failed { found.append("the composition: \(result.state.rawValue): \(result.detail)") }
                } else {
                    found.append("the composition gave it no result")
                }
                if pin.role == .row {
                    found += readiness.missing(pin.name, at: pin.sha)
                    found += manifests[pin.name] ?? []
                }
                reasons[pin.name] = found
            }
            return reasons
        }

        var wanted: [Fleet.Application.Tag.Row] { rows.filter { $0.pin.role == .row } }

        var summary: Swift.String {
            let wanted = wanted
            var text = "\(wanted.filter(\.closed).count) of \(wanted.count) rows are closed; \(wanted.filter(\.may).count) may be tagged"
            let released = rows.filter { $0.pin.role == .released }.count
            let outside = rows.filter { $0.pin.role == .outside }.count
            if released > 0 { text += "; \(released) more have the tag already" }
            if outside > 0 { text += "; \(outside) more were never released and are not in the set" }
            return text
        }

        var lines: [Swift.String] { rows.map(\.line) + [summary] }
    }
#endif
