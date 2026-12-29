#if Command
    import Package_Manager_Model
    import Fleet

    extension Fleet.Application.Traps {
        struct Part {
            let targets: [Swift.String]
            let paths: [Swift.String]
            let exposed: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Application.Traps.Part {
        typealias Graph = Fleet.Application.Break.Graph

        init(root: Swift.String, targets: [Swift.String]) async throws(Fleet::Fleet.Error) {
            try self.init(targets, in: try await Graph.of(root))
        }

        init(_ wanted: [Swift.String], in graph: Graph) throws(Fleet::Fleet.Error) {
            var targets: [Swift.String] = []
            var paths: [Swift.String] = []
            for name in wanted where !targets.contains(name) {
                guard let target = graph.targets[name], Self.isListed(target) else {
                    let known = graph.targets.values.filter(Self.isListed).map { "\($0.name)" }.sorted()
                    throw .configuration("the package has no target \(name) with code of its own; it has \(known.joined(separator: ", "))")
                }
                targets.append(name)
                paths.append(target.path.map { "\($0)" } ?? "Sources/\(name)")
            }
            let built = graph.reached(from: targets)
            let unread = graph.targets.filter { $0.value.kind != .test && !built.contains($0.key) }.keys
            let used = unread.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion(graph.reached(from: [$1])) }
            self.init(targets: targets, paths: paths, exposed: Swift.Set(built.intersection(used).map(Self.module)))
        }

        func holds(_ file: Swift.String) -> Swift.Bool { paths.contains { file.hasPrefix("\($0)/") } }

        private static func isListed(_ target: Package.Manifest.Target) -> Swift.Bool { target.kind == .regular || target.kind == .executable }

        private static func module(_ target: Swift.String) -> Swift.String {
            Swift.String(target.map { $0.isLetter || $0.isNumber ? $0 : "_" })
        }
    }
#endif
