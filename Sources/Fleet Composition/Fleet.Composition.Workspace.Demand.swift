#if Command
    internal import Package_Manager_Model
    internal import Fleet

    extension Fleet.Composition.Workspace {
        struct Demand: Swift.Sendable, Swift.Hashable {
            let member: Swift.String
            let package: Swift.String
            let trait: Swift.String
            let condition: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Composition.Workspace.Demand {
        static func met(by members: [Fleet.Composition.Member]) -> [Swift.String: Swift.Set<Swift.String>] {
            var enabling: [Swift.String: [Swift.String: [Swift.String]]] = [:]
            var demands: [Self] = []
            for member in members {
                let name = "\(member.name)"
                enabling[name] = member.manifest.traits.reduce(into: [:]) { $0[$1.name] = $1.enabledTraits }
                for dependency in member.manifest.dependencies {
                    demands += dependency.traits.map { trait in
                        .init(member: name, package: "\(dependency.identity)".lowercased(), trait: trait.name, condition: trait.condition?.traits ?? [])
                    }
                }
            }
            var on: [Swift.String: Swift.Set<Swift.String>] = [:]
            func turn(_ package: Swift.String, _ trait: Swift.String) -> Swift.Bool {
                guard on[package, default: []].insert(trait).inserted else { return false }
                for enabled in enabling[package]?[trait] ?? [] { _ = turn(package, enabled) }
                return true
            }
            for package in enabling.keys { _ = turn(package, "default") }
            var isChanged = true
            while isChanged {
                isChanged = false
                for demand in demands where demand.condition.isEmpty || on[demand.member]?.isDisjoint(with: demand.condition) == false {
                    isChanged = turn(demand.package, demand.trait) || isChanged
                }
            }
            return on
        }
    }
#endif
