#if Command
    import Product_Macro
    package import Fleet
    package import Source_Profile

    extension Fleet.Source.Policy {
        @Memberwise
        package struct Lint: Sendable {
            package let document: Document
            package let rules: [Fleet::Fleet.Source.Check.ID]
            package let correctable: [Fleet::Fleet.Source.Check.ID]
        }
    }
#endif
