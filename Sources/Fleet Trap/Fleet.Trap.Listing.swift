#if Command
    package import Source
    package import Source_Identity
    internal import Path
    package import Fleet
    package import Fleet_Reason

    extension Fleet.Trap {
        package struct Listing {
            package let places: [Fleet.Trap]
            package let undecided: [Fleet.Trap]
            package let stated: [Fleet.Trap]
            package let harmless: [Fleet.Trap]
            package let faults: [Source::Source.Identity: Fleet.Reason.Fault]
            package let below: Swift.Int
        }
    }

    extension Fleet.Trap.Listing {
        package static func of(_ modules: [Fleet.Trap.Module], reasons: [Swift.String: [Fleet.Reason]] = [:]) -> Fleet.Trap.Listing {
            var reader = Reader()
            for module in modules { reader.add(module) }
            return reader.listing(reasons: reasons)
        }

        package static var most: Swift.Int { 16 }

        package var all: [Fleet.Trap] { places + undecided + stated + harmless }

        package func filtered(_ holds: (Fleet.Trap) -> Swift.Bool) -> Fleet.Trap.Listing {
            .init(places: places.filter(holds), undecided: undecided.filter(holds), stated: stated.filter(holds), harmless: harmless.filter(holds), faults: faults, below: below)
        }
    }

    extension Fleet.Trap.Listing {
        init(_ gathering: Gathering, texts: [Fleet.Trap.File: Fleet.Trap.Text], reasons: [Swift.String: [Fleet.Reason]], exposed: Swift.Set<Swift.String> = []) {
            let record = Record(gathering, texts: texts, reasons: reasons, exposed: exposed)
            let safe = record.sites { $0.claim == .safe }
            let written = record.reasons.filter { gathering.bodies[$0.key.body].own }
            var needless: [Fleet.Trap.Site: Fleet.Reason] = [:]
            var lists: [List: [Fleet.Trap]] = [:]
            let carried = Carried(gathering)
            var carrying: Swift.Set<Swift.Int> = []
            var seen: Swift.Set<Swift.String> = []
            func list(_ cleared: [Swift.Int: Swift.Set<Fleet.Trap.Spot>], _ holds: (Fleet.Trap.Site) -> Swift.Bool) {
                let recorded = Swift.Set(written.filter { $0.value.claim == .precondition && needless[$0.key] == nil }.map(\.key.body)).union(carrying)
                var scan = Scan(gathering.without(cleared), recorded: recorded)
                for (number, body) in gathering.bodies.enumerated() where body.own {
                    guard let text = texts[.init(package: body.package, path: body.file)] else { continue }
                    var found: [(found: Fleet.Trap.Found, causes: [Fleet.Trap.Site])] = body.found.filter { !$0.carried }.map { ($0, []) }
                    for call in body.calls where holds(.init(body: number, spot: call.spot)) {
                        guard let place = scan.place(call, in: number) else { continue }
                        found.append((place.found, place.causes))
                    }
                    for one in found.sorted(by: { ($0.found.start, $0.found.kind.rawValue) < ($1.found.start, $1.found.kind.rawValue) }) where !one.found.expanded {
                        let place = scan.untested(one.found, in: number)
                        let code = text.quoted(place.start, place.end)
                        let site = Fleet.Trap.Site(body: number, spot: place.spot)
                        guard holds(site), !code.isEmpty, seen.insert("\(body.file):\(place.start):\(place.end):\(place.kind.rawValue)").inserted else { continue }
                        let position = text.position(place.start)
                        let isCarried = record.reasons[site] == nil && carried.holds(place, in: number)
                        if isCarried { carrying.insert(number) }
                        let trap = Fleet.Trap(
                            kind: place.kind,
                            file: body.file,
                            line: position.line,
                            column: position.column,
                            code: code,
                            reason: isCarried ? "\(place.reason), and the declaration carries the condition" : place.reason,
                            place: record.place(place, in: number),
                            causes: one.causes.compactMap { gathering.cause($0, record) },
                            partial: record.partial(place, in: number)
                        )
                        let list: List =
                            switch record.reasons[site]?.claim {
                            case .safe: .harmless
                            case .precondition: .stated
                            default: isCarried ? .stated : place.shown != nil ? .places : .undecided
                            }
                        lists[list, default: []].append(trap)
                    }
                }
            }
            func left() -> [Fleet.Trap.Site: Fleet.Reason] {
                let used = Swift.Set(((lists[.harmless] ?? []) + (lists[.stated] ?? [])).map(\.place))
                return written.filter { !used.contains($0.value.place) && needless[$0.key] == nil }
            }
            while true {
                let known = carrying
                (lists, seen) = ([:], [])
                list(safe) { _ in true }
                if carrying != known { continue }
                let unused = left()
                if !unused.isEmpty {
                    let apart = Swift.Set(unused.keys).union(needless.keys)
                    list(record.apart(from: apart, safe)) { apart.contains($0) }
                }
                let more = left()
                for (site, reason) in more { needless[site] = reason }
                if !more.values.contains(where: { $0.claim == .precondition }) { break }
            }
            var faults: [Source::Source.Identity: Fleet.Reason.Fault] = [:]
            for reason in needless.values { faults[reason.place] = .needless }
            for place in record.shares { faults[place] = .shared }
            func sorted(_ list: List) -> [Fleet.Trap] {
                (lists[list] ?? []).sorted { ($0.file.description, $0.line, $0.column, $0.kind.rawValue) < ($1.file.description, $1.line, $1.column, $1.kind.rawValue) }
            }
            self.init(
                places: sorted(.places),
                undecided: sorted(.undecided),
                stated: sorted(.stated),
                harmless: sorted(.harmless),
                faults: faults,
                below: record.reasons.keys.count { !gathering.bodies[$0.body].own }
            )
        }
    }
#endif
