public enum Fleet {}

extension Fleet {
    public static let organization: Swift.String = "rule-codes"

    public static let interfaces: Swift.String = "rule-interfaces"

    public static let forks: Swift.String = "rule-forks"

    public static let products: Swift.String = "rule-works"

    public static let organizations: [Swift.String] = [organization, interfaces, products, forks, "rule-law"]

    public static let swept: [Swift.String] = [organization, interfaces, products, forks]
}
