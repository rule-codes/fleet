#if Command
    import Product_Macro
    internal import Fleet

    extension Fleet.Counted.Baseline {
        @Memberwise
        package struct Count: Hashable, Sendable {
            package let count: Swift.Int
            package let values: Swift.String
        }
    }
#endif
