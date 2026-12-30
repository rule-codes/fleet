#if Command
    internal import Fleet

    extension Fleet.Trap.Listing {
        struct Under {
            private let gathering: Gathering
            private let near: [Swift.String: Swift.Set<Swift.String>]
            private let loops: Loops
            private var lower: Gathering
            private var live: Fleet.Trap.Table<Swift.Bool>
            private var looped: Gathering
            private var awake: Swift.Set<Swift.Int> = []

            init(_ gathering: Gathering, near: [Swift.String: Swift.Set<Swift.String>]) {
                self.gathering = gathering
                self.near = near
                lower = gathering
                live = gathering.trapping(passed: false, near: near)
                loops = Loops(gathering, live: live, near: near)
                looped = gathering
                clear([:])
            }
        }
    }

    extension Fleet.Trap.Listing.Under {
        mutating func clear(_ safe: [Swift.Int: Swift.Set<Fleet.Trap.Spot>]) {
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

        func apart(_ sites: [Swift.Int: Swift.Set<Fleet.Trap.Spot>]) -> [Swift.Int: Swift.Set<Fleet.Trap.Spot>] { loops.without(sites) }

        func bodies(_ call: Fleet.Trap.Found, in number: Swift.Int) -> Swift.Set<Swift.Int> {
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
            return seen
        }
    }
#endif
