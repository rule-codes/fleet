#if Command
    internal import Product_Macro
    package import Fleet

    extension Fleet.Standard {
        @Memberwise
        package struct Shown: Hashable {
            package let clauses: [Clause.ID]
            package let code: [Swift.String]?
            package let tests: [Swift.String]
        }
    }
#endif
