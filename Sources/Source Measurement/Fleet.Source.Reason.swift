#if Command
    internal import JSON_Macros
    internal import Product_Macro

    extension Fleet.Source {
        @Coded
        @Memberwise
        package struct Reason: Swift.Error, Hashable, Sendable {
            package let code: Swift.String
            package let detail: Swift.String
        }
    }

    extension Fleet.Source.Reason: CustomStringConvertible {
        package var description: Swift.String { "\(code): \(detail)" }
    }
#endif
