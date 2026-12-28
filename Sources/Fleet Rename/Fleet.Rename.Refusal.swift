#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Rename {
        @Memberwise
        package struct Refusal: Swift.Error, Sendable, Hashable {
            package let site: Fleet.Rename.Site
            package let reason: Swift.String
        }
    }
#endif
