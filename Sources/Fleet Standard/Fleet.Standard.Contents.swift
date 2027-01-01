#if Command
    internal import Product_Macro
    package import Fleet

    extension Fleet.Standard {
        @Memberwise
        package struct Contents: Hashable {
            package let clauses: [Clause]
            @Default([])
            package let chapters: [Swift.String]
        }
    }
#endif
