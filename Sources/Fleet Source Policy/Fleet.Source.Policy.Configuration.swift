#if Command
    import Product_Macro
    package import Fleet
    package import Source_Profile

    extension Fleet.Source.Policy {
        @Memberwise
        package struct Configuration: Sendable {
            package let engine: Fleet::Fleet.Source.Engine.ID
            package let predicate: Fleet::Fleet.Source.Check.ID
        }
    }
#endif
