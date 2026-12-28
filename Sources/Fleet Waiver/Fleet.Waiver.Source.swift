#if Command
    internal import Product_Macro
    package import Path
    internal import Fleet

    extension Fleet.Waiver {
        @Memberwise
        package struct Source: Sendable {
            package let path: Path::Path
            package let text: Swift.String
        }
    }
#endif
