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
            var group: [Swift.String] = []
            var room = limit
            for name in names.map(Self.escaped) {
                let size = name.utf8.count + 1
                if !group.isEmpty, size > room {
                    groups.append(group)
                    group = []
                    room = limit
                }
                group.append(name)
                room = size < room ? room - size : 0
            }
            if !group.isEmpty { groups.append(group) }
            return groups.map { "/`?(" + $0.joined(separator: "|") + ")`?\\(" }
        }
    }
#endif
