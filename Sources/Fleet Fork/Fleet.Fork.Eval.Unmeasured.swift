#if Command
    package import JSON
    import Product_Macro
    internal import Fleet

    extension Fleet.Fork.Eval {
        @Memberwise
        package struct Unmeasured: Swift.Sendable, Swift.Hashable {
            package var suite: Swift.String
            package var reason: Swift.String
        }
    }

    extension Fleet.Fork.Eval.Unmeasured {
        package var json: JSON { .object([("suite", .string(suite)), ("reason", .string(reason))]) }
    }
#endif
