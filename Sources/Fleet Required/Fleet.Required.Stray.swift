#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Required {
        @Memberwise
        package struct Stray: Hashable, Sendable {
            package let test: Test
            package let source: Swift.String?
        }
    }

    extension Fleet.Required.Stray {
        package static let broken = "J2"
    }
#endif
