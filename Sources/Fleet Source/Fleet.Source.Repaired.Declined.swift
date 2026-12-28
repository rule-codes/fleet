#if Command
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Source.Repaired {
        @Memberwise
        package struct Declined: Sendable, Equatable {
            package let file: Swift.String
            package let reason: Swift.String
        }
    }
#endif
