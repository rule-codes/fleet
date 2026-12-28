#if Command
    package import Git
    import Product_Macro
    import Fleet
    package import Version

    extension Fleet.Compare.Pins {
        @Memberwise
        package struct Pin: Sendable, Equatable {
            package let checkout: Swift.String
            package let revision: Git.Object.ID
            package var version: Version.Semantic? = nil
            package var isBranch: Swift.Bool = false
        }
    }
#endif
