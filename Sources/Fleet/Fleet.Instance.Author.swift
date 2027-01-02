import Product_Macro

extension Fleet.Instance {
    @Memberwise
    public struct Author: Swift.Sendable, Swift.Hashable {
        @Default("")
        public let name: Swift.String
        @Default("")
        public let address: Swift.String
    }
}
