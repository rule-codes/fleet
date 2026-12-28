#if Command
    import Product_Macro
    package import Fleet
    package import Source_Profile
    package import Version

    extension Fleet.Source.Policy {
        @Memberwise
        package struct Engine: Sendable {
            package let id: Fleet::Fleet.Source.Engine.ID
            package let platform: Platform
            package let version: Pin
            package let revision: Version.Opaque
            package let toolchain: Swift.String
            package let schema: Swift.String
            package let executable: Asset
        }
    }
#endif
