#if Command
    import Product_Macro
    internal import Fleet

    extension Fleet.Conformance.Question {
        @Memberwise
        package struct Generics: Sendable, Hashable {
            package let parameters: [Swift.String]
            package let constraints: [Swift.String]
        }
    }
#endif
