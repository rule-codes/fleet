#if Manifest
    public import File_System
    public import Path
    public import SwiftSyntax

    extension Manifest.Graph {
        public struct Target: Sendable {
            public let name: Swift::String
            public let kind: Kind
            public let path: Path::Path?
            public let position: AbsolutePosition
            public var edges: [Edge]
            public var c: Swift::Bool
        }
    }

    extension Manifest.Graph.Target {
        public var directory: File.Directory? {
            (path ?? Path::Path(checking: (kind == .test ? "Tests/" : "Sources/") + name)).map { File.Directory($0) }
        }
    }

    extension Manifest.Graph.Target: Swift.Equatable {}
    extension Manifest.Graph.Target: Swift.Hashable {}
#endif
