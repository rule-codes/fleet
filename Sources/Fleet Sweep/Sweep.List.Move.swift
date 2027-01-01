#if Command
    internal import Git
    package import Sweep
    internal import Version

    extension Sweep::Sweep.List {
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

    extension Sweep::Sweep.List {
        package func moves(to resolved: [Entry], whole: Swift.Bool = true) -> [Move] {
            var fresh: [Swift.String: Entry] = [:]
            for entry in resolved where entry.role == .package { fresh[entry.name.lowercased()] = entry }
            var held: [Swift.String: Entry] = [:]
            for entry in entries where entry.role == .package { held[entry.name.lowercased()] = entry }
            let names = whole ? Swift.Set(fresh.keys).union(held.keys) : Swift.Set(fresh.keys)
            return names.sorted().compactMap { name in
                let (listed, resolved) = (held[name], fresh[name])
                guard listed?.commit != resolved?.commit || listed?.version != resolved?.version else { return nil }
                return .init(name: name, listed: listed, resolved: resolved)
            }
        }
    }

    extension Sweep::Sweep.List.Move {
        package func line(takers: Swift.Int) -> Swift.String {
            let packages = "taken by \(takers) of the list's packages, themselves or beneath them"
            return switch (listed, resolved) {
            case (let listed?, let resolved?): "\(name): the list has \(Self.text(listed)), a new user gets \(Self.text(resolved)); \(packages)"
            case (let listed?, nil): "\(name): the list has \(Self.text(listed)), a new user gets none; \(packages)"
            case (nil, let resolved?): "\(name): the list has none, a new user gets \(Self.text(resolved)); \(packages)"
            case (nil, nil): name
            }
        }

        private static func text(_ entry: Sweep::Sweep.List.Entry) -> Swift.String {
            "\(entry.version?.description ?? "no version") (\(entry.commit.description.prefix(7)))"
        }
    }
#endif
