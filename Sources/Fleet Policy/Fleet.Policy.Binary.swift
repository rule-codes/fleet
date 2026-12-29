#if Command
    public import Fleet
    public import Package

    extension Fleet.Policy {
        public struct Binary: Sendable, Hashable {
            public var repository: Fleet.Repository.Slug
            public var product: Package::Package.Product.Name

            public init(repository: Fleet.Repository.Slug, product: Package::Package.Product.Name) {
                self.repository = repository
                self.product = product
            }
        }
    }

    extension Fleet.Policy.Binary {
        public var address: Swift.String { "https://github.com/\(repository)" }
    }
#endif
