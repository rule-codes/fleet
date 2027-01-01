#if Command
    package import Fleet

    extension Fleet.Trap {
        struct Facts {
            var ranges: [Swift.String: Interval] = [:]
            var numbers: [Swift.String: Fraction] = [:]
            var floors: [Swift.String: Swift.String] = [:]
            var other: [Swift.String: Swift.Set<Swift.Int128>] = [:]
            var below: [Swift.String: Swift.Set<Swift.String>] = [:]
            var atMost: [Swift.String: Swift.Set<Swift.String>] = [:]
            var present: Swift.Set<Swift.String> = []
            var aliases: [Swift.String: Swift.String] = [:]
            var fresh: Swift.Set<Swift.String> = []
            var open: [Swift.String: Swift.String] = [:]
            var made: [Swift.String: Fleet.Trap.Node] = [:]
            var near: Swift.Set<Swift.String> = []
            var limits: [Swift.String: Fleet.Trap.Limit] = [:]
            var reaches: [Swift.String: Fleet.Trap.Reach] = [:]
            var path: Swift.Set<Swift.String>? = []
            var touched: Swift.Set<Swift.String> = []
            var unless: Swift.Set<Fleet.Trap.Relation>?
        }
    }

    extension Fleet.Trap.Facts {
        func resolved(_ key: Swift.String) -> Swift.String {
            aliases[key] ?? key
        }

        func isBelow(_ key: Swift.String, _ bound: Swift.String) -> Swift.Bool {
            reaches(resolved(key), resolved(bound), strict: true)
        }

        func isAtMost(_ key: Swift.String, _ bound: Swift.String) -> Swift.Bool {
            isBelow(key, bound) || resolved(key) == resolved(bound) || reaches(resolved(key), resolved(bound), strict: false)
        }

        private func reaches(_ key: Swift.String, _ bound: Swift.String, strict: Swift.Bool) -> Swift.Bool {
            var seen: Swift.Set<Swift.String> = []
            var waiting = [(key, false)]
            while let (next, passed) = waiting.popLast() {
                if next == bound, passed || !strict, next != key || passed { return true }
                guard seen.insert("\(next) \(passed)").inserted else { continue }
                if next.hasSuffix(".startIndex") { waiting.append(("\(next.dropLast(".startIndex".count)).endIndex", passed)) }
                for lower in Fleet.Trap.every(next, of: below) { waiting.append((lower, true)) }
                for lower in Fleet.Trap.every(next, of: atMost) { waiting.append((lower, passed)) }
            }
            return false
        }

        mutating func set(_ key: Swift.String, below bound: Swift.String) {
            below[resolved(key), default: []].insert(resolved(bound))
        }

        mutating func set(_ key: Swift.String, atMost bound: Swift.String) {
            atMost[resolved(key), default: []].insert(resolved(bound))
        }

        mutating func set(_ key: Swift.String, isNot value: Swift.Int128) {
            let key = resolved(key)
            guard !key.contains("+"), !key.contains("-") else { return }
            other[key, default: []].insert(value)
        }

        func isNot(_ key: Swift.String, _ value: Swift.Int128) -> Swift.Bool {
            other[resolved(key)]?.contains(value) == true
        }

        static func uses(_ node: Fleet.Trap.Node, _ name: Swift.String) -> Swift.Bool {
            node.kind == "declref_expr" && node.reference?.name == name || node.children.contains { uses($0, name) }
        }

        mutating func shadow(_ names: Swift.Set<Swift.String>) {
            touched.formUnion(names)
            near.subtract(names)
            other = other.filter { one in !names.contains { one.key == $0 || one.key.hasPrefix("\($0).") } }
            for name in names {
                open[name] = nil
                reaches[name] = nil
                made = made.filter { $0.key != name && !Self.uses($0.value, name) }
                limits = limits.filter { $0.key != name && !$0.key.hasPrefix("\(name).") }
            }
        }

        mutating func forget(_ changed: Swift.Set<Swift.String>, fresh: Swift.Bool = false) {
            guard !changed.isEmpty else { return }
            touched.formUnion(changed)
            func gone(_ key: Swift.String) -> Swift.Bool {
                !fresh && key.contains("()") || changed.contains { key == $0 || key.hasPrefix("\($0).") || key.hasPrefix("\($0)+") || key.hasPrefix("\($0)-") }
            }
            ranges = ranges.filter { !gone($0.key) }
            numbers = numbers.filter { !gone($0.key) }
            floors = floors.filter { !gone($0.key) && !gone($0.value) }
            other = other.filter { !gone($0.key) }
            present = present.filter { !gone($0) }
            aliases = aliases.filter { !gone($0.key) && !gone($0.value) }
            below = below.filter { !gone($0.key) }.mapValues { $0.filter { !gone($0) } }
            atMost = atMost.filter { !gone($0.key) }.mapValues { $0.filter { !gone($0) } }
        }
    }
#endif
