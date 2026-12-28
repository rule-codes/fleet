#if Command
    package import Path
    import Product_Macro

    extension Fleet.Source.Profile.Engine {
        @Memberwise
        package struct Configuration: Equatable, Sendable {
            package let digest: Fleet::Fleet.Source.Profile.Digest
            package let path: Path::Path
        }
    }
#endif
