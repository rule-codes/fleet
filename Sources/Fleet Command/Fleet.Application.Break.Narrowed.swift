#if Command
    import Package_Manager_Model
    import Fleet

    extension Fleet.Application.Break {
        struct Narrowed {
            let targets: [(target: Swift.String, path: Swift.String)]
            let suites: Swift.Set<Swift.String>
            let tests: [Swift.String]
            let cuts: [Swift.String: Swift.String]
        }
    }

    extension Fleet.Application.Break.Narrowed {
        typealias Graph = Fleet.Application.Break.Graph

        init(to wanted: [Swift.String], root: Graph, nested: Graph?) throws(Fleet::Fleet.Error) {
            var own: Swift.Set<Swift.String> = []
            var outer: Swift.Set<Swift.String> = []
            var targets: [(target: Swift.String, path: Swift.String)] = []
            for name in wanted where !targets.contains(where: { $0.target == name }) {
                guard let target = root.targets[name], Graph.isCode(target) else {
                    let known = root.targets.values.filter(Graph.isCode).map { "\($0.name)" }.sorted()
                    throw .configuration("the package has no target \(name) whose code can be broken; it has \(known.joined(separator: ", "))")
                }
                targets.append((name, Graph.path(of: target)))
                var inner = root.tests(of: name)
                var further = nested?.tests(of: name, below: root) ?? []
                let named = "\(name) Tests"
                if inner.contains(named) || further.contains(named) {
                    inner.removeAll { $0 != named }
                    further.removeAll { $0 != named }
                }
                guard !inner.isEmpty || !further.isEmpty else { throw .unmeasured("no test target of the package depends on \(name)") }
                own.formUnion(inner)
                outer.formUnion(further)
            }
            func plugins(_ graph: Graph) -> [Swift.String] { graph.targets.filter { $0.value.kind == .plugin }.map(\.key) }
            func programs(_ graph: Graph) -> [Swift.String] { graph.targets.filter { $0.value.kind == .executable }.map(\.key) }
            let further = nested.map { $0.reached(from: outer.union(plugins($0)).union(programs($0))) } ?? []
            let taken = further.compactMap { nested?.targets[$0] }.flatMap(Graph.named).flatMap { root.products[$0] ?? [] }
            let started = root.targets.filter { $0.value.kind == .executable && Graph.path(of: $0.value).hasPrefix("Tests/") }.map(\.key)
            let kept = root.reached(from: targets.map(\.target) + own + taken + plugins(root) + started)
            var cuts = [".": Self.cut(root, to: kept)]
            if let nested { cuts["Tests"] = Self.cut(nested, to: further) }
            self.init(
                targets: targets,
                suites: Swift.Set((own.isEmpty ? [] : ["."]) + (outer.isEmpty ? [] : ["Tests"])),
                tests: own.union(outer).sorted(),
                cuts: cuts
            )
        }

        private static func cut(_ graph: Graph, to kept: Swift.Set<Swift.String>) -> Swift.String {
            func list(_ names: some Swift.Sequence<Swift.String>) -> Swift.String {
                "[\(names.sorted().map { Swift.String(reflecting: $0) }.joined(separator: ", "))]"
            }
            let products = graph.products.filter { !$0.value.isEmpty && kept.isSuperset(of: $0.value) }.keys
            return """

                package.products.removeAll { !(\(list(products)) as Set<String>).contains($0.name) }
                package.targets.removeAll { !(\(list(kept)) as Set<String>).contains($0.name) }

                """
        }
    }
#endif
