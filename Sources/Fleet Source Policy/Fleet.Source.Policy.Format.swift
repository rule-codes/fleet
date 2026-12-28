#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Source.Policy {
        @Memberwise
        package struct Format: Sendable {
            package let document: Document
            package let repair: Document
        }
    }
#endif
