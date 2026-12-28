#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Required {
        @Memberwise
        package struct Span: Hashable, Sendable {
            package let name: Swift.String
            package let line: Swift.Int
            package let first: Swift.Int
            package let last: Swift.Int
            package let role: Role
            @Default(false)
            package let expects: Swift.Bool
            @Default(false)
            package let refuses: Swift.Bool
            @Default(false)
            package let compares: Swift.Bool
            @Default(nil)
            package let body: Body?
        }
    }

    extension Fleet.Required.Span {
        func holds(_ line: Swift.Int) -> Swift.Bool { first <= line && line <= last }
    }
#endif
