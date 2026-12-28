public import Fleet

extension Fleet.Checkout {
    public enum Leaf: Swift.String, Swift.Sendable, Swift.Hashable, Swift.CaseIterable {
        case root
        case app
        case film
        case other
    }
}
