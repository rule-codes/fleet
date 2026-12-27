#if Command
    import Product_Macro
    package import Rule
    package import Source_Profile

    extension Rule.Source.Policy {
        @Memberwise
        package struct Asset: Sendable, Equatable {
            package let name: Swift.String
            package let digest: Rule::Rule.Source.Profile.Digest
            package let origin: Origin
        }
    }
#endif
