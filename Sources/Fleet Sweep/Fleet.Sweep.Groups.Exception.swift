#if Command
    internal import JSON
    internal import Product_Macro
    internal import Fleet
    internal import Fleet_Composition

    extension Fleet.Sweep.Groups {
        @Memberwise
        package struct Exception: Swift.Sendable, Swift.Equatable {
            package var name: Swift.String
            package var detail: Swift.String
        }
    }
#endif
