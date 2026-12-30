#if Command
    internal import Fleet

    extension Fleet.Counted.Plan {
        package struct Value: Sendable, Hashable {
            package let name: Swift.String
            package let type: Swift.String
            package let expression: Swift.String
            package let uses: [Swift.String]
            package var maker: Swift.String?
            package var bare: Swift.String?
        }
    }

    extension Fleet.Counted.Plan.Value {
        package static func bare(_ type: Swift.String) -> Swift.String { "bare \(type)" }
    }
#endif
