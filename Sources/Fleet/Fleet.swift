public enum Fleet {}

extension Fleet {
    package static var organization: Swift.String { Instance.current.organization }

    package static var interfaces: Swift.String { Instance.current.interfaces }

    package static var forks: Swift.String { Instance.current.forks }

    package static var products: Swift.String { Instance.current.products }

    package static var organizations: [Swift.String] { Instance.current.organizations }

    package static var swept: [Swift.String] { Instance.stated([organization, interfaces, products, forks]) }
}
