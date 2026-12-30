#if Command
    import Fleet

    extension Fleet.Application.Allocations {
        struct Halted: Swift.Hashable {
            let test: Swift.String
            let name: Swift.String
            let why: Swift.String
        }
    }

    extension Fleet.Application.Allocations.Halted {
        var text: Swift.String { "the hand-written counted call \"\(test)\" \(why)" }

        var pattern: Swift.String { "/`?" + Self.escaped(name) + "`?\\(" }

        static func escaped(_ name: Swift.String) -> Swift.String {
            name.map { "\\^$.|?*+()[]{}".contains($0) ? "\\\($0)" : "\($0)" }.joined()
        }

        static func patterns(of names: [Swift.String], limit: Swift.Int = 100_000) -> [Swift.String] {
            var groups: [[Swift.String]] = []
            var length = 0
            for name in names.map(Self.escaped) {
                if groups.isEmpty || length + name.utf8.count + 1 > limit {
                    groups.append([])
                    length = 0
                }
                groups[groups.count - 1].append(name)
                length += name.utf8.count + 1
            }
            return groups.map { "/`?(" + $0.joined(separator: "|") + ")`?\\(" }
        }
    }
#endif
