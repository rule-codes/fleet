#if Command
    import Product_Macro

    extension Manifest.Traits {
        @Memberwise
        public struct Change: Sendable, Equatable {
            public let identity: Swift::String
            public let added: [Swift::String]
            public let removed: [Swift::String]
        }
    }

    extension Manifest.Traits.Change: Swift.Hashable {}
#endif
