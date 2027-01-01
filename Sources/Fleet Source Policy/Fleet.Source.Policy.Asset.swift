#if Command
    import Product_Macro
    package import Fleet
    package import Lint_Check

    extension Fleet.Source.Policy {
        @Memberwise
        package struct Asset: Sendable, Equatable {
            package let name: Swift.String
            package let digest: Lint_Place::Lint.Check.Profile.Digest
            package let origin: Origin
        }
    }
#endif
