#if Command
    import Product_Macro
    package import Rule
    package import Source_Profile
    package import Version

    extension Rule.Source.Policy {
        @Memberwise
        package struct Engine: Sendable {
            package let id: Rule::Rule.Source.Engine.ID
            package let platform: Platform
            package let version: Pin
            package let revision: Version.Opaque
            package let toolchain: Swift.String
            package let schema: Swift.String
            package let executable: Asset
        }
    }
#endif
