#if Command
    internal import Fleet

    extension Fleet.Counted {
        package struct Closure: Sendable, Hashable {
            package let arity: Swift.Int
            package let result: Swift.String
        }
    }
#endif
