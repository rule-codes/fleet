#if Command
    import Product_Macro
    internal import Fleet

    extension Fleet.Counted.Baseline {
        @Memberwise
        package struct Count: Hashable, Sendable {
            package var count: Swift.Int
            package let values: Swift.String
            package var apart: Swift.Int? = nil
        }
    }
#endif
