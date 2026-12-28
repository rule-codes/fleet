#if Command
    internal import Path
    internal import Fleet
    internal import Fleet_Reason

    extension Fleet.Trap.Listing {
        struct Record {
            let gathering: Gathering
            let texts: [Fleet.Trap.File: Fleet.Trap.Text]
            let near: [Swift.String: Swift.Set<Swift.String>]
            private let ground: Ground
            private var lower: Gathering
            private var live: [Swift.Bool]
            private let loops: Loops
            private var looped: Gathering
            private var awake: Swift.Set<Swift.Int> = []
            private(set) var reasons: [Fleet.Trap.Site: Fleet.Reason] = [:]
            private var settled: [Fleet.Trap.Site: Fleet.Reason.Place] = [:]

            init(
                _ gathering: Gathering,
                texts: [Fleet.Trap.File: Fleet.Trap.Text],
                reasons: [Swift.String: [Fleet.Reason]]
            ) {
                self.gathering = gathering
                self.texts = texts
                let near = gathering.near()
                self.near = near
                ground = Ground(gathering, texts: texts, near: near)
                lower = gathering
                live = gathering.trapping(passed: false, near: near)
                loops = Loops(gathering, live: live, near: near)
                looped = gathering
                clear()
                match(reasons)
            }
        }
    }

    extension Fleet.Trap.Listing.Record {
        private mutating func match(_ written: [Swift.String: [Fleet.Reason]]) {
            let named = written.mapValues { Swift.Dictionary(grouping: $0, by: \.place.name) }
            let candidates = gathering.bodies.indices.flatMap { number -> [(site: Fleet.Trap.Site, found: Fleet.Trap.Found, reasons: [Fleet.Reason])] in
                let body = gathering.bodies[number]
                guard let known = named[body.package] else { return [] }
                return (body.found + body.calls).compactMap { found in
                    guard !found.expanded, let reasons = known[Self.name(found, in: body)] else { return nil }
                    return (.init(body: number, spot: found.spot), found, reasons)
                }
            }
            guard !candidates.isEmpty else { return }
            typealias Named = [Fleet.Reason.Place: Fleet.Trap.Site]
            var rounds: [(reasons: [Fleet.Trap.Site: Fleet.Reason], places: [Fleet.Trap.Site: Fleet.Reason.Place])] = []
            while true {
                var next: [Fleet.Trap.Site: Fleet.Reason] = [:]
                var settling: [Fleet.Trap.Site: Fleet.Reason.Place] = [:]
                var first: [Swift.String: Named] = [:]
                var shared: [Swift.String: Swift.Set<Fleet.Reason.Place>] = [:]
                let places = candidates.map { place($0.found, in: $0.site.body) }
                for (candidate, place) in zip(candidates, places) {
                    let package = gathering.bodies[candidate.site.body].package
                    let position = ground.position(candidate.found, in: candidate.site.body)
                    if let known = first[package, default: [:]].updateValue(position, forKey: place), known != position { shared[package, default: []].insert(place) }
                }
                for (candidate, place) in zip(candidates, places) {
                    let body = gathering.bodies[candidate.site.body]
                    guard !(shared[body.package]?.contains(place) ?? false) else { continue }
                    let same = candidate.reasons.filter { $0.place.name == place.name && (body.own ? $0.place.digest : ground.base($0.place.digest)) == place.digest }
                    if let reason = same.first { (next[candidate.site], settling[candidate.site]) = (reason, place) }
                }
                if next == reasons { return }
                if let first = rounds.firstIndex(where: { $0.reasons == next }) {
                    for round in rounds[first...] {
                        reasons.merge(round.reasons) { known, _ in known }
                        settled.merge(round.places) { known, _ in known }
                    }
                    clear()
                    return
                }
                rounds.append((next, settling))
                reasons = next
                clear()
            }
        }

        private mutating func clear() {
            let safe = sites { $0.claim == .safe }
            lower = gathering.without(safe)
            live = lower.trapping(passed: false, near: near)
            looped = gathering.without(loops.without(safe))
            awake = loops.numbers.reduce(into: []) { awake, one in
                let body = looped.bodies[one.key]
                guard
                    body.found.contains(where: { $0.kind != .unseen || $0.filled })
                        || body.calls.contains(where: { !looped.reached($0, in: one.key, near: near) { live[$0] && loops[$0] != one.value }.isEmpty })
                else { return }
                awake.insert(one.value)
            }
        }

        func sites(_ holds: (Fleet.Reason) -> Swift.Bool) -> [Swift.Int: Swift.Set<Fleet.Trap.Spot>] {
            reasons.reduce(into: [:]) { sites, one in
                if holds(one.value) { sites[one.key.body, default: []].insert(one.key.spot) }
            }
        }

        private static func name(_ found: Fleet.Trap.Found, in body: Fleet.Trap.Body) -> Swift.String {
            Fleet.Reason.Place([body.file.description, body.name, found.kind.rawValue], code: []).name
        }

        func place(_ found: Fleet.Trap.Found, in number: Swift.Int) -> Fleet.Reason.Place {
            if let place = settled[.init(body: number, spot: found.spot)] { return place }
            let body = gathering.bodies[number]
            let text = texts[.init(package: body.package, path: body.file)]
            let kind = found.kind.rawValue
            let beside = ground.beside(number, constant: found.constant)
            let place = Fleet.Reason.Place(
                [body.file.description, body.name, kind],
                code: [
                    kind, text?.quoted(found.start, found.end) ?? "", "\(found.start - body.start)", text?.quoted(body.start, body.end) ?? "",
                    "\(found.callees.isEmpty ? 0 : beneath(found, in: number))", "\(beside.below)",
                ]
            )
            guard let above = beside.all else { return place }
            return .init(name: place.name, digest: ground.joined(place.digest, above))
        }

        private func beneath(_ call: Fleet.Trap.Found, in number: Swift.Int) -> Swift.UInt64 {
            var seen: Swift.Set<Swift.Int> = []
            let loop = loops[number]
            func called(_ call: Fleet.Trap.Found, in number: Swift.Int) -> [Swift.Int] {
                gathering.reached(call, in: number, near: near) { callee in
                    if let loop, loops[callee] == loop { awake.contains(loop) } else { live[callee] }
                }
            }
            var waiting = called(call, in: number)
            while let next = waiting.popLast() {
                guard seen.insert(next).inserted else { continue }
                let body = loop != nil && loops[next] == loop ? looped.bodies[next] : lower.bodies[next]
                for call in body.calls { waiting += called(call, in: next) }
            }
            return Fleet.Trap.Listing.Ground.hash(seen.map { "\(ground.values($0))" }.sorted())
        }
    }
#endif
