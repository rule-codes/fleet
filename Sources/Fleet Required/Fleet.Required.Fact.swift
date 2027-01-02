#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Required {
        @Memberwise
        package struct Fact: Hashable, Sendable {
            package let name: Swift.String
            package let line: Swift.Int
            package let body: Body
            @Default(false)
            package let isSettable: Swift.Bool
            @Default(false)
            package let isFailable: Swift.Bool
            @Default(false)
            package let isLiteral: Swift.Bool
            @Default(false)
            package let isHandover: Swift.Bool
            @Default(nil)
            package let construction: Fleet.Required.Construction?
            @Default(nil)
            package let delegation: Fleet.Required.Delegation?
            @Default(nil)
            package let handed: [Swift.String]?
            @Default(nil)
            package let restatement: Fleet.Required.Restatement?
            @Default(nil)
            package let keeping: Fleet.Required.Keeping?
            @Default(nil)
            package let reading: Fleet.Required.Reading?
            @Default(false)
            package let isFixed: Swift.Bool
            @Default(nil)
            package let alias: Swift.String?
            @Default(false)
            package let isEveryValue: Swift.Bool
            @Default(nil)
            package let parts: [Swift.String]?
            @Default(nil)
            package let forwarded: Swift.String?
            @Default([])
            package let wrappings: [Fleet.Required.Wrapping]
        }
    }
#endif
