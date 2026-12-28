#if Command
    import Product_Macro
    import Fleet

    extension Fleet.Conformance {
        @Memberwise
        package struct Conformer: Sendable, Hashable {
            package let type: Swift.String
            package let protocols: Swift.Set<Swift.String>
        }
    }
#endif
