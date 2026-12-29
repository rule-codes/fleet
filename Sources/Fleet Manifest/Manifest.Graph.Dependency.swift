#if Manifest
    public import Git
    public import Path
    public import SwiftSyntax

    extension Manifest.Graph {
        public struct Dependency: Sendable {
            public let identity: Swift::String
            public let location: Git.Remote.Location?
            public let name: Swift::String?
            public let path: Path::Path?
            public let traits: Swift::Bool
            public let requested: Swift::Set<Swift::String>
            public let position: AbsolutePosition
        }
    }
#endif
