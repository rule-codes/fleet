#if Command
    import Fleet
    import Product_Macro

    extension Fleet.Application.Sweep.Heads {
        @Memberwise
        package struct Entry: Sendable, Equatable {
            package let name: Swift.String
            package let owner: Swift.String
            package let sha: Swift.String
            @Default("") package let description: Swift.String
            @Default(nil) package let main: Swift.String?
        }
    }
#endif
