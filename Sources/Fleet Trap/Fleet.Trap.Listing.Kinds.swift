#if Command
    internal import Fleet

    extension Fleet.Trap.Listing {
        struct Kinds {
            private let gathering: Gathering
            private let homes: [Swift.String: Swift.String]
            private let overriding: Swift.Set<Swift.String>
            private let conforms: [Swift.String: Swift.Set<Swift.String>]

            init(_ gathering: Gathering) {
                self.gathering = gathering
                var homes: [Swift.String: Swift.String] = [:]
                var conforms: [Swift.String: Swift.Set<Swift.String>] = [:]
                for shape in gathering.shapes where !shape.extends { conforms[shape.usr] = shape.conforms }
                for shape in gathering.shapes where conforms[shape.usr] != nil {
                    if shape.extends { conforms[shape.usr]?.formUnion(shape.conforms) }
                    for member in shape.members { homes[member] = shape.usr }
                }
                self.homes = homes
                overriding = gathering.index.overriding.values.reduce(into: []) { $0.formUnion($1) }
                self.conforms = conforms
            }
        }
    }

    extension Fleet.Trap.Listing.Kinds {
        func answers(to usr: Swift.String, in body: Fleet.Trap.Body) -> [Swift.String] {
            let answers = gathering.answers(to: usr)
            guard let subjects = body.subjects[usr], !answers.isEmpty else { return answers }
            return answers.filter { answer in
                guard let home = homes[answer], !gathering.index.protocols.contains(home), !overriding.contains(answer) else { return true }
                return subjects.contains { admits(home, as: $0, body.demands) }
            }
        }

        private func admits(_ home: Swift.String, as subject: Swift.String, _ demands: [Swift.String: Swift.Set<Swift.String>]) -> Swift.Bool {
            if let demanded = demands[subject] { return demanded.subtracting(Fleet.Trap.Standard.markers).isSubset(of: Fleet.Trap.every(home, of: conforms)) }
            let type = "s:\(Fleet.Trap.Index.nominal(subject))"
            guard conforms[type] != nil, type.hasSuffix("V") || type.hasSuffix("O") else { return true }
            return type == home
        }
    }
#endif
