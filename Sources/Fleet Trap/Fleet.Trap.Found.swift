#if Command
    package import Fleet

    extension Fleet.Trap {
        struct Found: Hashable {
            let kind: Kind
            let start: Swift.Int
            let end: Swift.Int
            var reason: Swift.String
            var callees: [Swift.String] = []
            var passed: Swift.Bool
            var stated = false
            var isGiven = false
            var filled = false
            var shown: Swift.Set<Swift.String>?
            var given: [Swift.Set<Swift.String>?] = []
            var tested: Swift.Set<Swift.String> = []
            var receiver: Swift.String?
            var needs: Swift.Set<Relation>?
            var carried = false
            var idle = false
            var handed = false
            var vague = false
            var expanded = false
            var entry: Entry?
            var values: Handed?
            var constant: Swift.Set<Swift.String>?
        }
    }

    extension Fleet.Trap.Found {
        var spot: Fleet.Trap.Spot { .init(kind: kind, start: start, end: end) }

        var traps: Swift.Bool { kind != .unseen || filled }
    }
#endif
