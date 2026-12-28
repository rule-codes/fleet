#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Rename {
        @Memberwise
        package struct Outcome: Sendable {
            package let text: Swift.String
            package let applied: [Fleet.Rename.Site]
            package let refused: [Fleet.Rename.Refusal]
        }
    }
#endif
