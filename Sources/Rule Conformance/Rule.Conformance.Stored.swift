#if Command
    internal import Product_Macro
    internal import Rule

    extension Rule.Conformance {
        @Memberwise
        package struct Stored: Sendable, Hashable {
            package let owner: Swift.String
            package let names: Swift.Set<Swift.String>
            package let types: [Swift.String]
            package let end: Swift.Int
        }
    }
#endif
