#if Command
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Readme.Interface {
        @Memberwise
        package struct Symbol: Sendable, Hashable {
            package let kind: Swift.String
            package let name: Swift.String
        }
    }
#endif
