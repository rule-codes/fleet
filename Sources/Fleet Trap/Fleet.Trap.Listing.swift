#if Command
    internal import Path
    package import Fleet
    package import Fleet_Reason

    extension Fleet.Trap {
        package struct Listing {
            package let places: [Fleet.Trap]
            package let undecided: [Fleet.Trap]
            package let stated: [Fleet.Trap]
            package let harmless: [Fleet.Trap]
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
    }

    extension Fleet.Trap.Listing {
        init(_ gathering: Gathering, texts: [Fleet.Trap.File: Fleet.Trap.Text], reasons: [Swift.String: [Fleet.Reason]]) {
            let record = Record(gathering, texts: texts, reasons: reasons)
            let recorded = Swift.Set(record.sites { $0.claim == .precondition }.keys.filter { gathering.bodies[$0].own })
            var scan = Scan(gathering.without(record.sites { $0.claim == .safe }), recorded: recorded)
            var lists: [List: [Fleet.Trap]] = [:]
            var seen: Swift.Set<Swift.String> = []
            for (number, body) in gathering.bodies.enumerated() where body.own {
                guard let text = texts[.init(package: body.package, path: body.file)] else { continue }
                var found: [(found: Fleet.Trap.Found, causes: [Fleet.Trap.Site])] = body.found.filter { !$0.carried }.map { ($0, []) }
                for call in body.calls {
                    guard let place = scan.place(call, in: number) else { continue }
                    found.append((place.found, place.causes))
                }
                for one in found.sorted(by: { ($0.found.start, $0.found.kind.rawValue) < ($1.found.start, $1.found.kind.rawValue) }) where !one.found.expanded {
                    let place = scan.untested(one.found, in: number)
                    let code = text.quoted(place.start, place.end)
                    guard !code.isEmpty, seen.insert("\(body.file):\(place.start):\(place.end):\(place.kind.rawValue)").inserted else { continue }
                    let position = text.position(place.start)
                    let trap = Fleet.Trap(
                        kind: place.kind,
                        file: body.file,
                        line: position.line,
                        column: position.column,
                        code: code,
                        reason: place.reason,
                        place: record.place(place, in: number),
                        causes: one.causes.compactMap { gathering.cause($0, record) }
                    )
                    let reason = record.reasons[.init(body: number, spot: place.spot)]
                    let list: List =
                        switch reason?.claim {
                        case .safe: .harmless
                        case .precondition: .stated
                        default: place.shown != nil ? .places : .undecided
                        }
                    lists[list, default: []].append(trap)
                }
            }
            func sorted(_ list: List) -> [Fleet.Trap] {
                (lists[list] ?? []).sorted { ($0.file.description, $0.line, $0.column, $0.kind.rawValue) < ($1.file.description, $1.line, $1.column, $1.kind.rawValue) }
            }
            self.init(
                places: sorted(.places),
                undecided: sorted(.undecided),
                stated: sorted(.stated),
                harmless: sorted(.harmless),
                below: record.reasons.keys.count { !gathering.bodies[$0.body].own }
            )
        }
    }
#endif
