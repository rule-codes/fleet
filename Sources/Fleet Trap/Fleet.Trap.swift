#if Command
    package import Source
    package import Source_Identity
    import Product_Macro
    package import Path
    package import Fleet

    extension Fleet {
        @Memberwise
        package struct Trap: Sendable, Hashable {
            package let kind: Kind
            package let file: Path::Path
            package let line: Swift.Int
            package let column: Swift.Int
            package let code: Swift.String
            package let reason: Swift.String
            package let place: Source::Source.Identity
            package let causes: [Cause]
            package let partial: Swift.Bool
        }
    }
#endif
