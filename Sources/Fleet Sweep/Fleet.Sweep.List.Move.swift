#if Command
    internal import Git
    package import Fleet
    internal import Version

    extension Fleet.Sweep.List {
        package struct Move: Swift.Sendable, Swift.Equatable {
            package let name: Swift.String
            package let listed: Entry?
            package let resolved: Entry?

            package init(name: Swift.String, listed: Entry?, resolved: Entry?) {
                self.name = name
                self.listed = listed
                self.resolved = resolved
            }
        }
    }

    extension Fleet.Sweep.List {
        package func moves(to resolved: [Entry], whole: Swift.Bool = true) -> [Move] {
            var fresh: [Swift.String: Entry] = [:]
            for entry in resolved where entry.role == .package { fresh[entry.key] = entry }
            var held: [Swift.String: Entry] = [:]
            for entry in entries where entry.role == .package { held[entry.key] = entry }
            let names = whole ? Swift.Set(fresh.keys).union(held.keys) : Swift.Set(fresh.keys)
            return names.sorted().compactMap { name in
                let (listed, resolved) = (held[name], fresh[name])
                guard listed?.sha != resolved?.sha || listed?.version != resolved?.version else { return nil }
                return .init(name: name, listed: listed, resolved: resolved)
            }
        }
    }

    extension Fleet.Sweep.List.Move {
        package func line(takers: Swift.Int) -> Swift.String {
            let packages = "taken by \(takers) of the list's packages, themselves or beneath them"
            return switch (listed, resolved) {
            case (let listed?, let resolved?): "\(name): the list has \(Self.text(listed)), a new user gets \(Self.text(resolved)); \(packages)"
            case (let listed?, nil): "\(name): the list has \(Self.text(listed)), a new user gets none; \(packages)"
            case (nil, let resolved?): "\(name): the list has none, a new user gets \(Self.text(resolved)); \(packages)"
            case (nil, nil): name
            }
        }

        private static func text(_ entry: Fleet.Sweep.List.Entry) -> Swift.String {
            "\(entry.version?.description ?? "no version") (\(entry.sha.description.prefix(7)))"
        }
    }
#endif
