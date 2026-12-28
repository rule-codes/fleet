#if Command
    internal import Path
    internal import Rule
    internal import Rule_Reason

    extension Rule.Trap.Listing {
        struct Record {
            let gathering: Gathering
            let texts: [Rule.Trap.File: Rule.Trap.Text]
            let near: [Swift.String: Swift.Set<Swift.String>]
            private let ground: Ground
            private var lower: Gathering
            private var live: [Swift.Bool]
            private(set) var reasons: [Rule.Trap.Site: Rule.Reason] = [:]
            private var settled: [Rule.Trap.Site: Rule.Reason.Place] = [:]

            init(
                _ gathering: Gathering,
                texts: [Rule.Trap.File: Rule.Trap.Text],
                reasons: [Swift.String: [Rule.Reason]]
            ) {
                self.gathering = gathering
                self.texts = texts
                let near = gathering.near()
                self.near = near
                ground = Ground(gathering, texts: texts, near: near)
                lower = gathering
                live = gathering.trapping(passed: false, near: near)
                match(reasons)
            }
        }
    }

    extension Rule.Trap.Listing.Record {
        private mutating func match(_ written: [Swift.String: [Rule.Reason]]) {
            let named = written.mapValues { Swift.Dictionary(grouping: $0, by: \.place.name) }
            let candidates = gathering.bodies.indices.flatMap { number -> [(site: Rule.Trap.Site, found: Rule.Trap.Found, reasons: [Rule.Reason])] in
                let body = gathering.bodies[number]
                guard let known = named[body.package] else { return [] }
                return (body.found + body.calls).compactMap { found in
                    guard !found.expanded, let reasons = known[Self.name(found, in: body)] else { return nil }
                    return (.init(body: number, spot: found.spot), found, reasons)
                }
            }
            guard !candidates.isEmpty else { return }
            typealias Named = [Rule.Reason.Place: Rule.Trap.Site]
            var rounds: [(reasons: [Rule.Trap.Site: Rule.Reason], places: [Rule.Trap.Site: Rule.Reason.Place])] = []
            while true {
                var next: [Rule.Trap.Site: Rule.Reason] = [:]
                var settling: [Rule.Trap.Site: Rule.Reason.Place] = [:]
                var first: [Swift.String: Named] = [:]
                var shared: [Swift.String: Swift.Set<Rule.Reason.Place>] = [:]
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
            lower = gathering.without(sites { $0.claim == .safe })
            live = lower.trapping(passed: false, near: near)
        }

        func sites(_ holds: (Rule.Reason) -> Swift.Bool) -> [Swift.Int: Swift.Set<Rule.Trap.Spot>] {
            reasons.reduce(into: [:]) { sites, one in
                if holds(one.value) { sites[one.key.body, default: []].insert(one.key.spot) }
            }
        }

        private static func name(_ found: Rule.Trap.Found, in body: Rule.Trap.Body) -> Swift.String {
            Rule.Reason.Place([body.file.description, body.name, found.kind.rawValue], code: []).name
        }

        func place(_ found: Rule.Trap.Found, in number: Swift.Int) -> Rule.Reason.Place {
            if let place = settled[.init(body: number, spot: found.spot)] { return place }
            let body = gathering.bodies[number]
            let text = texts[.init(package: body.package, path: body.file)]
            let kind = found.kind.rawValue
            let beside = ground.beside(number, constant: found.constant)
            let place = Rule.Reason.Place(
                [body.file.description, body.name, kind],
                code: [
                    kind, text?.quoted(found.start, found.end) ?? "", "\(found.start - body.start)", text?.quoted(body.start, body.end) ?? "",
                    "\(found.callees.isEmpty ? 0 : beneath(found, in: number))", "\(beside.below)",
                ]
            )
            guard let above = beside.all else { return place }
            return .init(name: place.name, digest: ground.joined(place.digest, above))
        }

        private func beneath(_ call: Rule.Trap.Found, in number: Swift.Int) -> Swift.UInt64 {
            var seen: Swift.Set<Swift.Int> = []
            var waiting = called(call, in: number)
            while let next = waiting.popLast() {
                guard seen.insert(next).inserted else { continue }
                for call in lower.bodies[next].calls where call.needs != [] { waiting += called(call, in: next) }
            }
            return Rule.Trap.Listing.Ground.hash(seen.map { "\(ground.values($0))" }.sorted())
        }

        private func called(_ call: Rule.Trap.Found, in number: Swift.Int) -> [Swift.Int] {
            let reach = near[lower.bodies[number].module] ?? []
            return call.callees.flatMap { lower.owners[$0] ?? [] }.filter { live[$0] && reach.contains(lower.bodies[$0].module) }
        }
    }
#endif
