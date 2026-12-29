#if Command
    public import Lint_Place
    internal import Fleet

    extension Lint.Place.Repository {
        public var words: [Swift::String] {
            let name = Fleet.Repository.Name.namespace(name) ?? name.lowercased()
            return (name.hasPrefix("swift-") ? Swift::String(name.dropFirst(6)) : name)
                .split(separator: "-")
                .map { Swift::String($0) }
        }
    }
#endif
