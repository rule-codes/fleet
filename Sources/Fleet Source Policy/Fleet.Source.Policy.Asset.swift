#if Command
    import Product_Macro
    package import Fleet
    package import Source_Profile

    extension Fleet.Source.Policy {
        @Memberwise
        package struct Asset: Sendable, Equatable {
            package let name: Swift.String
            package let digest: Fleet::Fleet.Source.Profile.Digest
            package let origin: Origin
        }
    }
#endif
