#if Manifest
    public import SwiftSyntax

    extension Manifest.Graph {
        public struct Product: Sendable {
            public let name: Swift::String
            public let targets: [Swift::String]
            public let position: AbsolutePosition
            public var dynamic: Swift::Bool = false
        }
    }
#endif
