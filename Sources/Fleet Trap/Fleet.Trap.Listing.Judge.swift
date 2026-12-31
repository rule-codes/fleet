#if Command
    internal import Fleet

    extension Fleet.Trap.Listing {
        struct Judge {
            let gathering: Gathering
            let traps: Fleet.Trap.Table<Swift.Bool>
            let shown: Fleet.Trap.Table<[Swift.Set<Swift.String>]>
            private var known: [Call: Fleet.Trap.Verdict] = [:]
            private var under: [Call: Swift.Int] = [:]
            private var assumed = Swift.Int.max
            private var left = 20_000

            init(_ gathering: Gathering, traps: Fleet.Trap.Table<Swift.Bool>, shown: Fleet.Trap.Table<[Swift.Set<Swift.String>]>) {
                self.gathering = gathering
                self.traps = traps
                self.shown = shown
            }
        }
    }

    extension Fleet.Trap.Listing.Judge {
        fileprivate struct Call: Hashable {
            let body: Swift.Int
            let values: Fleet.Trap.Handed
        }

        private static var depth: Swift.Int { 48 }

        mutating func verdict(on call: Fleet.Trap.Found) -> Fleet.Trap.Verdict? {
            guard !call.vague, call.callees.count == 1, let values = call.values, let usr = call.callees.first else { return nil }
            let called = Fleet.Trap.every(usr, of: gathering.owners).filter { gathering.bodies[$0].symbols.contains(usr) }
            guard !called.isEmpty else { return nil }
            var whole = Fleet.Trap.Verdict(safe: true)
            for number in called {
                let one = verdict(number, values)
                whole.safe = whole.safe && one.safe
                whole.ways += one.ways.compactMap { gathering.mapped($0, call, gathering.bodies[number].parameters) }
                whole.take(one.causes)
            }
            if call.shown == nil { whole.ways = [] }
            return whole
        }

        private func unread(_ number: Swift.Int) -> Fleet.Trap.Verdict {
            .init(safe: false, ways: shown[number], causes: gathering.causes([number], traps))
        }

        private mutating func verdict(_ number: Swift.Int, _ values: Fleet.Trap.Handed) -> Fleet.Trap.Verdict {
            guard traps[number] else { return .init(safe: true) }
            let body = gathering.bodies[number]
            guard let source = body.source else { return unread(number) }
            var values = values
            if let own = source.own, let receiver = values.receiver { values.types[own] = receiver }
            values.receiver = nil
            values = values.standing(for: source.fractions)
            let asked = Call(body: number, values: values)
            if let known = known[asked] { return known }
            if let level = under[asked] {
                assumed = Swift.min(assumed, level)
                return .init(safe: true)
            }
            guard left > 0, (0..<Self.depth).contains(under.count) else { return unread(number) }
            left -= 1
            let level = under.count
            under[asked] = level
            let outer = assumed
            assumed = .max
            defer {
                under[asked] = nil
                assumed = Swift.min(outer, assumed < level ? assumed : .max)
            }
            let reading = Fleet.Trap.Reading.again(body, source, values, gathering.index)
            let cleared = Fleet.Trap.every(number, of: gathering.cleared)
            let found = reading.found.filter { !cleared.contains($0.spot) }
            var verdict = Fleet.Trap.Verdict(safe: found.isEmpty, ways: found.filter { $0.kind != .unseen }.compactMap(\.shown))
            verdict.take(found.filter(\.traps).map { .init(body: number, spot: $0.spot) })
            for call in reading.calls where call.needs != [] && !cleared.contains(call.spot) {
                let callees = call.callees.flatMap { Fleet.Trap.every($0, of: gathering.owners) }
                guard callees.contains(where: { traps[$0] }) else { continue }
                if let one = self.verdict(on: call) {
                    verdict.safe = verdict.safe && one.safe
                    verdict.ways += one.ways
                    if !one.safe { verdict.take(one.causes) }
                } else {
                    verdict.safe = false
                    verdict.ways += gathering.reached(call, shown)
                    verdict.take(gathering.causes(callees, traps))
                }
            }
            verdict.ways = verdict.ways.reduce(into: []) { ways, one in if ways.count < 16, !ways.contains(one) { ways.append(one) } }
            if assumed >= level { known[asked] = verdict }
            return verdict
        }
    }

    extension Fleet.Trap.Reading {
        static func again(_ body: Fleet.Trap.Body, _ source: Fleet.Trap.Source, _ values: Fleet.Trap.Handed, _ index: Fleet.Trap.Index) -> Self {
            var reading = Self(index: index, parameters: .init(body.parameters))
            reading.making = source.making
            reading.hidden = source.hidden
            reading.capturing = true
            reading.again = true
            var facts = Fleet.Trap.Facts()
            for relation in source.state { facts.take(relation) }
            reading.read(values.written(in: source.tree), facts: facts, handed: values, defaults: source.parameters)
            return reading
        }
    }
#endif
