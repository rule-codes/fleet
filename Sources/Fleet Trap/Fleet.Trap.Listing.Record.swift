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
            private var named: Under
            private var answered: Under
            private(set) var reasons: [Fleet.Trap.Site: Fleet.Reason] = [:]
            private(set) var shares: Swift.Set<Fleet.Reason.Place> = []
            private var settled: [Fleet.Trap.Site: Fleet.Reason.Place] = [:]

            init(
                _ gathering: Gathering,
                texts: [Fleet.Trap.File: Fleet.Trap.Text],
                reasons: [Swift.String: [Fleet.Reason]],
                exposed: Swift.Set<Swift.String> = []
            ) {
                self.gathering = gathering
                self.texts = texts
                let near = gathering.near()
                self.near = near
                ground = Ground(gathering, texts: texts, near: near, exposed: exposed)
                named = Under(gathering.named(), near: near)
                answered = Under(gathering, near: near)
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
            let owned = Swift.Set(gathering.bodies.filter(\.own).map(\.package))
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
                    if let reason = same.first {
                        (next[candidate.site], settling[candidate.site]) = (reason, place)
                    } else if body.own, partial(candidate.found, in: candidate.site.body),
                        let reason = candidate.reasons.first(where: { $0.place.name == place.name && ground.base($0.place.digest) == ground.base(place.digest) })
                    {
                        (next[candidate.site], settling[candidate.site]) = (reason, reason.place)
                    }
                }
                shares = shared.filter { owned.contains($0.key) }.values.reduce(into: []) { $0.formUnion($1) }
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
            named.clear(safe)
            answered.clear(safe)
        }

        func sites(_ holds: (Fleet.Reason) -> Swift.Bool) -> [Swift.Int: Swift.Set<Fleet.Trap.Spot>] {
            reasons.reduce(into: [:]) { sites, one in
                if holds(one.value) { sites[one.key.body, default: []].insert(one.key.spot) }
            }
        }

        func apart(from left: Swift.Set<Fleet.Trap.Site>, _ sites: [Swift.Int: Swift.Set<Fleet.Trap.Spot>]) -> [Swift.Int: Swift.Set<Fleet.Trap.Spot>] {
            answered.apart(sites).reduce(into: [:]) { apart, one in
                apart[one.key] = one.value.filter { !left.contains(.init(body: one.key, spot: $0)) }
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
            let below = found.vague ? [] : named.bodies(found, in: number)
            let place = Fleet.Reason.Place(
                [body.file.description, body.name, kind],
                code: [
                    kind, text?.quoted(found.start, found.end) ?? "", "\(found.start - body.start)", text?.quoted(body.start, body.end) ?? "",
                    "\(found.callees.isEmpty ? 0 : hash(below))", "\(beside.below)",
                ]
            )
            guard body.own else { return place }
            let answers = answered.bodies(found, in: number).subtracting(below)
            let above = answers.isEmpty ? beside.all : Fleet.Trap.Listing.Ground.hash(["\(beside.all ?? 0)", "\(hash(answers))"])
            return above.map { .init(name: place.name, digest: ground.joined(place.digest, $0)) } ?? place
        }

        func partial(_ found: Fleet.Trap.Found, in number: Swift.Int) -> Swift.Bool {
            guard gathering.bodies[number].own else { return false }
            return ground.beside(number, constant: found.constant).partial || ground.exposed(number)
        }

        private func hash(_ bodies: Swift.Set<Swift.Int>) -> Swift.UInt64 {
            Fleet.Trap.Listing.Ground.hash(bodies.map { "\(ground.values($0))" }.sorted())
        }
    }
#endif
