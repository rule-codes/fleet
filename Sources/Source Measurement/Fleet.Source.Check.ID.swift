#if Command
    internal import JSON_Macros
    internal import Product_Macro

    extension Fleet.Source.Check {
        @Coded
        @Memberwise
        package struct ID: Hashable, Sendable {
            package let engine: Fleet::Fleet.Source.Engine.ID
            package let token: Swift.String
        }
    }
#endif
