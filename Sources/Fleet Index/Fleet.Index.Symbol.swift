#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Index {
        @Memberwise
        package struct Symbol: Hashable, Sendable {
            package let kind: Kind
            package let name: Swift.String
            package let identifier: Swift.String
        }
    }
#endif
