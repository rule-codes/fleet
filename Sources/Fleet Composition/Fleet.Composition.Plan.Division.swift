#if Command
    package import Fleet

    extension Fleet.Composition.Plan {
        package struct Division: Swift.Sendable {
            package let nodes: [Swift.String: Node]

            package init(nodes: [Swift.String: Node]) {
                self.nodes = nodes
            }
        }
    }

    extension Fleet.Composition.Plan.Division {
        package func part(_ id: Swift.String, testing tested: [Swift.String]) -> Fleet.Composition.Plan.Part {
            let members = tested.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion(closure(of: $1)) }
            return .init(id: id, tested: tested, members: members.sorted(), files: weight(of: members))
        }

        package func halves(of part: Fleet.Composition.Plan.Part, without done: Swift.Set<Swift.String>) -> [Fleet.Composition.Plan.Part] {
            let left = part.tested.filter { !done.contains($0) }
            guard left.count > 1 else { return [] }
            var rest = left.map { (name: $0, closure: closure(of: $0)) }
            var chosen: Swift.Set<Swift.String> = []
            var members: Swift.Set<Swift.String> = []
            func next() -> (cost: Swift.Int, name: Swift.String, closure: Swift.Set<Swift.String>)? {
                let costs = rest.map { (cost: weight(of: $0.closure.subtracting(members)), name: $0.name, closure: $0.closure) }
                return chosen.isEmpty ? costs.max { $0.cost < $1.cost } : costs.min { $0.cost < $1.cost }
            }
            while chosen.count < left.count / 2, let taken = next() {
                rest.removeAll { $0.name == taken.name }
                chosen.insert(taken.name)
                members.formUnion(taken.closure)
            }
            return [left.filter(chosen.contains), left.filter { !chosen.contains($0) }].map { self.part(part.id, testing: $0) }
        }

        package func lightens(_ part: Fleet.Composition.Plan.Part, without done: Swift.Set<Swift.String>) -> Swift.Bool {
            guard let larger = halves(of: part, without: done).map(\.files).max() else { return false }
            let whole = self.part(part.id, testing: part.tested.filter { !done.contains($0) }).files
            return larger <= whole / 10 * 9
        }

        func closure(of name: Swift.String) -> Swift.Set<Swift.String> {
            var seen: Swift.Set<Swift.String> = [name]
            var queue = [name]
            while let next = queue.popLast() {
                for dependency in nodes[next]?.dependencies ?? [] where nodes[dependency] != nil && seen.insert(dependency).inserted {
                    queue.append(dependency)
                }
            }
            return seen
        }

        func weight(of names: Swift.Set<Swift.String>) -> Swift.Int {
            names.reduce(0) { Self.sum(Self.sum($0, nodes[$1]?.files ?? 0), 5) }
        }

        static func sum(_ one: Swift.Int, _ other: Swift.Int) -> Swift.Int {
            let (sum, isLost) = one.addingReportingOverflow(other)
            guard isLost else { return sum }
            return other > 0 ? .max : .min
        }

        func outside(_ names: Swift.Set<Swift.String>) -> Swift.Set<Swift.String> {
            names.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion(nodes[$1]?.outside ?? []) }.subtracting(["swiftlang/swift-syntax"])
        }

        func twins(of names: Swift.Set<Swift.String>) -> Swift.Set<Swift.String> {
            outside(names).reduce(into: []) { $0.formUnion(Self.twins(at: $1)) }
        }

        package static func twins(at address: Swift.String) -> Swift.Set<Swift.String> {
            let parts = address.lowercased().split(separator: "/").map(Swift.String.init)
            guard let owner = parts.first, let name = parts.last, parts.count == 2 else { return [] }
            var found: Swift.Set<Swift.String> = [name, "\(owner)-\(name)"]
            if owner == Fleet.forks, name.hasPrefix("apple-") { found.insert(Swift.String(name.dropFirst("apple-".count))) }
            return found
        }

        func clash(_ one: Swift.Set<Swift.String>, _ other: Swift.Set<Swift.String>) -> Swift.Bool {
            !twins(of: one).isDisjoint(with: other.map { $0.lowercased() }) || !twins(of: other).isDisjoint(with: one.map { $0.lowercased() })
        }
    }
#endif
