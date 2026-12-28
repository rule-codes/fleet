#if Command
    import Product_Macro
    import Fleet

    extension Fleet.Compare.Declaration {
        @Memberwise
        package struct Call: Sendable, Hashable {
            package let name: Swift.String
            package let labels: [Swift.String]
        }
    }
#endif
