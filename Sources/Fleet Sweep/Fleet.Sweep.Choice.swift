#if Command
    package import JSON
    internal import Fleet

    extension Fleet.Sweep {
        package struct Choice: Swift.Sendable, Swift.Equatable {
            package let moved: Swift.Bool
            package let owed: [Swift.String]
            package let shards: [[Swift.String]]

            package init(
                heads: [Swift.String: Swift.String],
                names: [Swift.String],
                state: JSON,
                identity: Swift.String,
                only: [Swift.String] = [],
                relint: Swift.Bool = false
            ) {
                var kept: [Swift.String: Swift.String] = [:]
                for (name, sha) in state["heads"].object ?? [] { kept[name] = Swift.String(sha) }
                self.moved = kept != heads
                var linted: [Swift.String: Swift.String] = [:]
                if !relint && only.isEmpty {
                    for (name, value) in state["lint"].object ?? [] { linted[name] = Swift.String(value) }
                }
                let owed = names.filter { name in
                    (only.isEmpty || only.contains(name))
                        && linted[name] != "\(heads[name] ?? "") \(identity)"
                }
                self.owed = owed
                self.shards = Self.shards(owed)
            }
        }
    }

    extension Fleet.Sweep.Choice {

        package static func checks(_ names: [Swift.String]) -> [[Swift.String]] {
            shards(names, of: 10, at: 256)
        }

        package static func shards(_ names: [Swift.String], of size: Swift.Int = 25, at most: Swift.Int = 24) -> [[Swift.String]] {
            let count = Swift.min(names.indices.filter { $0.isMultiple(of: size) }.count, most)
            guard count > 0 else { return [] }
            return (0..<count).map { number in names.enumerated().filter { $0.offset % count == number }.map(\.element) }
        }

        package var json: JSON {
            .object([("shards", .array(shards.map { .array($0.map(JSON.string)) }))])
        }
    }
#endif
