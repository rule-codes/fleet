#if Command
    internal import Fleet

    extension Fleet.Required {
        package struct Wrapping: Hashable, Sendable {
            package let property: Swift.String
            package let name: Swift.String
            package let type: Swift.String
        }
    }
#endif
