#if Command
    internal import Fleet

    extension Fleet.Trap.Listing {
        struct Carried {
            private let gathering: Gathering
            private let conforms: [Swift.String: Swift.Set<Swift.String>]

            init(_ gathering: Gathering) {
                self.gathering = gathering
                conforms = gathering.shapes.reduce(into: [:]) { $0[$1.usr, default: []].formUnion($1.conforms.union($1.refines)) }
            }
        }
    }

    extension Fleet.Trap.Listing.Carried {
        func holds(_ found: Fleet.Trap.Found, in number: Swift.Int) -> Swift.Bool {
            guard found.isGiven, [.call, .index, .precondition].contains(found.kind) else { return false }
            let body = gathering.bodies[number]
            if body.isUnsafe { return true }
            guard !Fleet.Trap.every(body.spelled, of: Fleet.Trap.Standard.conditions).isDisjoint(with: Fleet.Trap.every(body.holder, of: conforms)) else { return false }
            return body.spelled != "subscript(_:)" || takesPosition(body)
        }

        private func takesPosition(_ body: Fleet.Trap.Body) -> Swift.Bool {
            Fleet.Trap.every(body.holder, of: gathering.positions).contains { position in
                body.taken.contains(position) || body.taken.contains("$sSny\(position.dropFirst(2).dropLast())GD")
            }
        }
    }
#endif
