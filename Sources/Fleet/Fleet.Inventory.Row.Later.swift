import Product_Macro

extension Fleet.Inventory.Row {
    @Memberwise
    public struct Later: Swift.Sendable, Swift.Hashable {
        public let document: Swift.String
        public let follows: Swift.Bool
        public let reason: Swift.String
    }
}
