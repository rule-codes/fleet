#if Command
    internal import IETF_RFC_9923
    package import JSON
    internal import Fleet

    extension Fleet.Sweep.Choice {
        package struct Count: Swift.Sendable, Swift.Equatable {
            package let owed: [Swift.String]
            package let keys: [Swift.String: Swift.String]

            package init(
                heads: [Swift.String: Swift.String],
                names: [Swift.String],
                dependencies: [Swift.String: [Swift.String]],
                state: JSON,
                toolchain: Swift.String,
                only: [Swift.String] = [],
                under kinds: [Swift.String] = ["hops"]
            ) {
                var keys: [Swift.String: Swift.String] = [:]
                for name in names {
                    var reached: Swift.Set<Swift.String> = []
                    var next = dependencies[name] ?? []
                    while let each = next.popLast() {
                        guard each != name, reached.insert(each).inserted else { continue }
                        next += dependencies[each] ?? []
                    }
                    let below = reached.sorted().map { "\($0)@\(heads[$0] ?? "")" }.joined(separator: " ")
                    keys[name] = "\(toolchain) \(heads[name] ?? "") \(Self.digest(below))"
                }
                var counted: [Swift.String: [Swift.String: Swift.String]] = [:]
                if only.isEmpty {
                    for kind in kinds {
                        for (name, value) in state[kind].object ?? [] { counted[kind, default: [:]][name] = Swift.String(value) }
                    }
                }
                self.owed = names.filter { name in
                    (only.isEmpty || only.contains(name)) && kinds.contains { counted[$0]?[name] != keys[name] }
                }
                self.keys = keys
            }
        }
    }

    extension Fleet.Sweep.Choice.Count {
        package var json: JSON {
            .object([
                ("shards", .array(Fleet.Sweep.Choice.shards(owed).map { .array($0.map(JSON.string)) })),
                ("keys", .object(owed.compactMap { name in keys[name].map { (name, .string($0)) } })),
            ])
        }

        static func digest(_ text: Swift.String) -> Swift.String {
            let hex = Swift.String(IETF.RFC.`9923`.`FNV-1a`<Swift.UInt64>.hash(text.utf8), radix: 16)
            return Swift.String((Swift.String(repeating: "0", count: 16) + hex).suffix(16))
        }
    }
#endif
