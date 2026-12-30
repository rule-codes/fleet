#if Command
    internal import Fleet

    extension Fleet.Trap.Listing {
        struct Scan {
            let gathering: Gathering
            private let trapping: Fleet.Trap.Table<Swift.Bool>
            private let traps: Fleet.Trap.Table<Swift.Bool>
            private let carrying: Fleet.Trap.Table<Swift.Bool>
            private let own: Fleet.Trap.Table<Swift.Bool>
            private let shown: Fleet.Trap.Table<[Swift.Set<Swift.String>]>
            private let stated: Fleet.Trap.Table<Swift.Bool>
            private let recorded: Swift.Set<Swift.Int>
            private let callers: [Swift.Int: [(body: Swift.Int, call: Fleet.Trap.Found)]]
            private var judge: Judge

            init(_ gathering: Gathering, recorded: Swift.Set<Swift.Int>) {
                self.gathering = gathering
                self.recorded = recorded
                trapping = gathering.trapping(passed: true)
                traps = gathering.trapping(passed: false)
                carrying = gathering.carrying(trapping)
                own = gathering.trapping(passed: false, carrying: carrying)
                shown = gathering.shown()
                stated = Fleet.Trap.Table(gathering.bodies.enumerated().map { recorded.contains($0) || $1.found.contains(where: \.stated) }, absent: false)
                callers = gathering.callers()
                judge = Judge(gathering, traps: traps, shown: shown)
            }
        }
    }

    extension Fleet.Trap.Listing.Scan {
        mutating func place(_ call: Fleet.Trap.Found, in number: Swift.Int) -> (found: Fleet.Trap.Found, causes: [Fleet.Trap.Site])? {
            let bodies = gathering.bodies
            let callees = call.callees.flatMap { gathering.owners[$0] ?? [] }
            if call.needs == [], recorded.isDisjoint(with: callees) { return nil }
            if call.idle, callees.allSatisfy({ !bodies[$0].own && (call.given.isEmpty || !stated[$0]) }) { return nil }
            if call.handed, call.vague || !callees.contains(where: { bodies[$0].own ? stated[$0] : own[$0] }) { return nil }
            let needs = callees.contains { bodies[$0].own && !call.vague ? stated[$0] || carrying[$0] : trapping[$0] }
            let holds = callees.contains { !bodies[$0].own && !trapping[$0] && traps[$0] }
            guard needs || holds else { return nil }
            let verdict = judge.verdict(on: call)
            if verdict?.safe ?? false, recorded.isDisjoint(with: callees) { return nil }
            var place = call
            let ways = verdict?.ways ?? gathering.reached(call, shown)
            place.shown = ways.first { gathering.entered($0, number, callers) } ?? ways.first
            let hidden = !needs && place.shown == nil
            place.reason += hidden ? " holds a trap that no argument is seen to reach" : " has a precondition or can trap"
            let causes = verdict?.causes ?? []
            return (place, causes.isEmpty ? gathering.causes(callees, traps) : causes)
        }

        func untested(_ found: Fleet.Trap.Found, in number: Swift.Int) -> Fleet.Trap.Found {
            guard let roots = found.shown, !gathering.entered(roots, number, callers) else { return found }
            var place = found
            place.shown = nil
            place.reason += ", and no caller in the package is seen to hand on an untested value"
            return place
        }
    }
#endif
