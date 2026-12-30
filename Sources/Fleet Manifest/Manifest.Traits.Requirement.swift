#if Command
    public import Package
    import Product_Macro

    extension Manifest.Traits {
        @Memberwise
        public struct Requirement: Sendable, Equatable {
            public let product: Package::Package.Product.Name
            public let target: Swift::String
            public let traits: Swift::Set<Swift::String>
            public let isNamed: Swift::Bool
        }
    }

    extension Manifest.Traits.Requirement {
        public func isMet(by named: Swift::Set<Swift::String>) -> Swift::Bool {
            isNamed || !traits.isDisjoint(with: named)
        }
    }

    extension Manifest.Traits.Requirement: Swift.Hashable {}
#endif
