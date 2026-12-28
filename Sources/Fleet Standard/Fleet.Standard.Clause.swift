#if Command
    internal import Product_Macro
    package import Fleet

    extension Fleet.Standard {
        @Memberwise
        package struct Clause: Hashable {
            package let id: ID
            package let title: Swift.String
        }
    }
#endif
