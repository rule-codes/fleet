#if Command
    import File_System
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        struct Listing: Swift.Sendable {
            let list: Sweep::Sweep.List
            let work: Swift.String
        }
    }

    extension Fleet.Application.Sweep.Listing {
        static let file = "list.json"

        static let folder = "listed"

        init?(in work: Swift.String) throws(Fleet::Fleet.Error) {
            let path = try Fleet.Application.Compose.path("\(work)/\(Self.file)")
            guard File(path).stat.isFile else { return nil }
            self.init(list: try .init(parsing: try Fleet::Fleet.Composition.text(at: path)), work: work)
        }

        static func tested(_ only: [Swift.String], in work: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let only = Fleet.Application.Sweep.Part.names(only)
            guard only.isEmpty else { return only }
            return try Self(in: work)?.list.rows ?? []
        }

        static func refuse(_ only: [Swift.String], outside names: [Swift.String]) throws(Fleet::Fleet.Error) {
            let held = Swift.Set(names)
            let unknown = Fleet.Application.Sweep.Part.names(only).filter { !held.contains($0) }
            guard unknown.isEmpty else {
                throw .configuration(
                    "--only names no repository of the graph: \(unknown.joined(separator: ", ")); name each without its owner, as spelled, such as ietf-rfc-5652"
                )
            }
        }

        static func refuse(_ only: [Swift.String], outsideGraphAt path: Swift.String) throws(Fleet::Fleet.Error) {
            guard !Fleet.Application.Sweep.Part.names(only).isEmpty else { return }
            try refuse(only, outside: try Fleet.Application.Sweep.graph(path).map(\.name))
        }

        func strangers(among nodes: [Fleet::Fleet.Composition.Plan.Node]) -> [Swift.String] {
            let organizations = Swift.Set(Fleet.organizations + list.repositories.map(\.slug.owner))
            return nodes.flatMap { node in
                node.outside.filter { organizations.contains(Swift.String($0.prefix { $0 != "/" })) }.map { "\(node.name) takes \($0)" }
            }
        }

        func kept(_ kind: Swift.String) throws(Fleet::Fleet.Error) -> Sweep::Sweep.List.Kept {
            try .init(lines: try Fleet.Application.Sweep.lines("\(work)/\(Self.folder)-\(kind).jsonl"))
        }
    }
#endif
