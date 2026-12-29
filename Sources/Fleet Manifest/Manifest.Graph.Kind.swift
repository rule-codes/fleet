#if Manifest
    extension Manifest.Graph {
        public enum Kind: Sendable, Equatable {
            case regular
            case macro
            case executable
            case test
            case other
        }
    }
#endif
