#if Manifest
    extension Manifest.Graph.Edge {
        public enum Reference: Sendable, Hashable {
            case target(Swift::String)
            case product(Swift::String, package: Swift::String)
        }
    }
#endif
