public import Fleet

extension Fleet.Checkout {
    public enum Key: Swift.Sendable, Swift.Hashable, Swift.CaseIterable {
        case repository
        case folder
        case dependency
        case target
        case kind
    }
}
