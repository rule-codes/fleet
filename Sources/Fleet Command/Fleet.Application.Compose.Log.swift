#if Command
    import Fleet

    extension Fleet.Application.Compose {
        struct Log: Swift.Equatable {
            var round: Swift.Int
            var stage: Swift.Int?
        }
    }

    extension Fleet.Application.Compose.Log {
        init?(name: Swift.String) {
            guard let match = name.wholeMatch(of: /build-([0-9]+)(?:-stage-([0-9]+))?\.log/), let round = Swift.Int(match.1) else { return nil }
            self.init(round: round, stage: match.2.flatMap { Swift.Int($0) })
        }

        var name: Swift.String { "build-\(round)\(stage.map { "-stage-\($0)" } ?? "").log" }

        static func newest(among names: [Swift.String]) -> Self? {
            names.compactMap(Self.init(name:)).max { ($0.round, $0.stage ?? .max) < ($1.round, $1.stage ?? .max) }
        }
    }
#endif
