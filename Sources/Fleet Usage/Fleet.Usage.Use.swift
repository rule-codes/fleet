#if Command
    import Product_Macro
    package import Fleet
    extension Fleet.Usage {
        @Memberwise
        package struct Use: Sendable, Hashable {
            package let name: Name
            package let dependents: [Swift.String]
        }
    }

    extension Fleet.Usage.Use {
        package var unused: Swift.Bool { dependents.isEmpty }
    }
#endif
