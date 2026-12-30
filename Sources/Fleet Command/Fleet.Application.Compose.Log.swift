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
            guard name.hasPrefix("build-"), name.hasSuffix(".log") else { return nil }
            let numbers = name.dropFirst("build-".count).dropLast(".log".count).split(separator: "-stage-", omittingEmptySubsequences: false)
            guard numbers.count <= 2, numbers.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { 0x30 <= $0 && $0 <= 0x39 } }) else { return nil }
            guard let round = numbers.first.flatMap({ Swift.Int($0) }) else { return nil }
            self.init(round: round, stage: numbers.dropFirst().first.flatMap { Swift.Int($0) })
        }

        var name: Swift.String { "build-\(round)\(stage.map { "-stage-\($0)" } ?? "").log" }

        static func newest(among names: [Swift.String]) -> Self? {
            names.compactMap(Self.init(name:)).max { ($0.round, $0.stage ?? .max) < ($1.round, $1.stage ?? .max) }
        }
    }
#endif
