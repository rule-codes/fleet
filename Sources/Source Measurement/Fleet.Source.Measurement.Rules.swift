#if Command
    import Product_Macro

    extension Fleet.Source.Measurement {
        @Memberwise
        package struct Rules: Sendable {
            package let active: [Fleet.Source.Check.ID]
            package let applicable: [Fleet.Source.Check.ID]
        }
    }
#endif
