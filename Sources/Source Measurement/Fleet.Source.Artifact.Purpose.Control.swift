#if Command
    internal import JSON_Macros
    internal import Product_Macro

    extension Fleet.Source.Artifact.Purpose {
        @Coded
        @Memberwise
        package struct Control: Hashable, Sendable {
            package let identity: Swift.String
            package let predicate: Fleet::Fleet.Source.Check.ID
            package let expectation: Expectation
        }
    }
#endif
