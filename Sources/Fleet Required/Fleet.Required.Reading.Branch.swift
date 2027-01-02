#if Command
    internal import Fleet

    extension Fleet.Required.Reading {
        package struct Branch: Hashable, Sendable {
            package let name: Swift.String
            package let position: Swift.Int?
            package let count: Swift.Int
        }
    }
#endif
