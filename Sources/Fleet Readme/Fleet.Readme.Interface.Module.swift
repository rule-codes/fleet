#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Readme.Interface {
        @Memberwise
        package struct Module: Sendable, Hashable {
            package let name: Swift.String
            package let symbols: [Symbol]
        }
    }
#endif
