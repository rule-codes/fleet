#if Command
    package import Git
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Laws {
        @Memberwise
        package struct Subject: Sendable, Hashable {
            package let name: Swift.String
            package let file: Git.Path
            package let line: Swift.Int
        }
    }
#endif
