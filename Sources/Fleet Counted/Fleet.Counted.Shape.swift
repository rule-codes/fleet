#if Command
    package import Fleet
    import Product_Macro

    extension Fleet.Counted {
        @Memberwise
        package struct Shape: Sendable, Hashable {
            package let parameters: [Swift.String]
            package let requirements: [Requirement]
            @Default(false)
            package let isClass: Swift.Bool
            @Default(false)
            package let isHeldNowhere: Swift.Bool
            @Default(false)
            package let isNonescapable: Swift.Bool
            @Default(false)
            package let isActor: Swift.Bool
            @Default([:])
            package let fields: [Swift.String: Swift.String]
        }
    }
#endif
