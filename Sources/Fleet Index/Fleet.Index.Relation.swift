#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Index {
        @Memberwise
        package struct Relation: Hashable, Sendable {
            package let roles: Role
            package let symbol: Symbol
        }
    }
#endif
