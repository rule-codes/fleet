#if Command
    import Package_Manager_Model
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Application.Compose {
        struct Reading {
            var members: [Fleet::Fleet.Composition.Member]
            var unreadable: [Unreadable]
        }
    }

    extension Fleet.Application.Compose.Reading {
        static let unreadable = Fleet::Fleet.Sweep.Outage.unreadable

        static func leaving(_ missing: Swift.Set<Swift.String>, among members: [Fleet::Fleet.Composition.Member]) -> [Unreadable] {
            let names = Swift.Set(missing.map { Package.Name(_unchecked: $0) })
            let indirect = Swift.Set(Fleet::Fleet.Composition.dependents(of: names, among: members))
            return members.compactMap { member in
                if !member.dependencies.isDisjoint(with: missing) {
                    return .init(member: member, detail: "it takes \(unreadable)")
                }
                guard indirect.contains(member.name) else { return nil }
                return .init(member: member, detail: "it depends on a package that needs \(unreadable)")
            }
        }
    }
#endif
