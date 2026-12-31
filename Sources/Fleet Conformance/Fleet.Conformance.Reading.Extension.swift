#if Command
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Conformance.Reading {
        @Memberwise
        package struct Extension: Sendable, Hashable {
            package let type: Swift.String
            package let protocols: Swift.Set<Swift.String>
            package let sendableWritten: Swift.Bool
            package let written: Swift.String
            @Default([])
            package let classed: Swift.Set<Swift.String>
        }
    }
#endif
