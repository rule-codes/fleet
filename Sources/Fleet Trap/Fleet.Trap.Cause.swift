#if Command
    package import Source
    package import Source_Identity
    package import Path
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Trap {
        @Memberwise
        package struct Cause: Sendable, Hashable {
            package let package: Swift.String
            package let file: Path::Path
            package let line: Swift.Int
            package let column: Swift.Int
            package let place: Source::Source.Identity
        }
    }
#endif
