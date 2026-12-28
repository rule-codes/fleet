internal import Fleet

extension Fleet.Checkout.Query {
    enum Fact: Swift.CaseIterable {
        case leaf
        case inferred
        case store
        case read
        case own
        case reach
        case tested
    }
}
