#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Conformance {
        @Memberwise
        package struct Question: Sendable, Hashable {
            package let subject: Subject
            package let conformance: Name
            package let type: Swift.String
            @Default(nil)
            package let generics: Generics?
        }
    }
#endif
