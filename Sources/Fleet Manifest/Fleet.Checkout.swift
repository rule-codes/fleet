#if Manifest
    public import File_System
    public import Git
    internal import Package_Manager_Syntax
    public import Fleet
    public import Fleet_Checkout

    extension Fleet.Checkout {
        public init(
            reading top: File.Path,
            repository: Fleet.Repository.Slug,
            folder: Git.Path? = nil,
            targets: some Swift.Sequence<Swift.String> = [],
            kinds: some Swift.Sequence<Fleet.Source.Kind> = []
        ) {
            let written = Swift.Set(targets).sorted()
            var packages = Manifest.Packages(top: top, folder: folder)
            let graph = packages.graph(at: packages.written)
            let leaf = packages.leaf(of: graph, folder: folder)
            var facts = graph.map { graph in written.compactMap { packages.facts(of: $0, in: graph) } } ?? []
            if let graph {
                let tested = Swift.Set(facts.compactMap(\.tested)).subtracting(written).sorted()
                facts += tested.compactMap { packages.facts(of: $0, in: graph) }
            }
            self.init(
                repository: repository,
                folder: folder,
                dependencies: graph?.dependencies.map(\.identity) ?? [],
                targets: written,
                kinds: kinds,
                leaf: leaf?.leaf,
                inferred: leaf?.inferred ?? false,
                store: graph.map { packages.store(in: $0) } ?? false,
                facts: facts
            )
        }
    }
#endif
