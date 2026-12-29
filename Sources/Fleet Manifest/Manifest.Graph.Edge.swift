#if Manifest
    public import SwiftSyntax

    extension Manifest.Graph {
        public struct Edge: Sendable {
            public var reference: Reference
            public let traits: [Swift::String]
            public let position: AbsolutePosition
        }
    }

    extension Manifest.Graph.Edge {
        public var gated: Swift::Bool { !traits.isEmpty }
    }
#endif
