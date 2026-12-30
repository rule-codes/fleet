import Product_Macro

extension Fleet.Inventory.Row {
    @Memberwise
    public struct Exclusion: Swift.Sendable, Swift.Hashable {
        public let what: [Swift.String]
        public let reason: Swift.String
        public let detail: Swift.String
    }
}
