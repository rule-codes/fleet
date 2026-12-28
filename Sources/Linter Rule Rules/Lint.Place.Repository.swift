#if Command
    public import Lint_Place
    public import Fleet

    extension Lint.Place.Repository {
        public init(_ repository: Fleet.Repository.Coordinate, standing: Fleet.Repository.Standing) {
            self.init(
                repository.name,
                kind: standing.kind,
                namespaces: standing.namespaces,
                neighbours: standing.neighbours
            )
        }
    }
#endif
