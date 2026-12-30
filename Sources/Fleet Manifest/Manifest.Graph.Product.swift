#if Manifest
    public import SwiftSyntax

    extension Manifest.Graph {
        public struct Product: Sendable {
            public let name: Swift::String
            public let targets: [Swift::String]
            public let position: AbsolutePosition
            public var dynamic: Swift::Bool
        }
    }

    extension Manifest.Graph.Product: Swift.Equatable {}
    extension Manifest.Graph.Product: Swift.Hashable {}
#endif
