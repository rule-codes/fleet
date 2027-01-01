#if Command
    package import Fleet
    package import JSON
    import Product_Macro
    package import Time

    extension Fleet.Sweep.Batch {
        @Memberwise
        package struct Change: Swift.Sendable, Swift.Equatable {
            package let moves: [Move]
            package let dependents: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Sweep.Batch.Change {
        package init(json: JSON) throws(Fleet.Error) {
            var moves: [Fleet.Sweep.Batch.Move] = []
            for move in json["moves"].array ?? [] { moves.append(try .init(json: move)) }
            self.init(moves: moves, dependents: Swift.Set((json["dependents"].array ?? []).map { Swift.String($0) }))
        }

        package var json: JSON {
            .object([("moves", .array(moves.map(\.json))), ("dependents", .array(dependents.sorted().map { .string($0) }))])
        }

        package var time: Time.Instant { moves.map(\.at).max() ?? .init(secondsSinceUnixEpoch: 0) }

        package var said: Swift.String { moves.map(\.said).joined(separator: " and ") }

        func joined(with other: Self) -> Self {
            .init(moves: moves + other.moves.filter { !moves.contains($0) }, dependents: dependents.union(other.dependents))
        }
    }
#endif
