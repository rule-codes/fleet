#if Command
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Source.Repaired {
        @Memberwise
        package struct Moved: Sendable, Equatable {
            package let from: Swift.String
            package let to: Swift.String
        }
    }
#endif
