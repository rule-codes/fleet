#if Command
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Limits {
        @Memberwise
        package struct Cost: Hashable, Sendable {
            package let wall: Swift.Duration
            package let processor: Swift.Duration
        }
    }

    extension Fleet.Limits.Cost {
        package static let format = "%6U %6S"

        package static func processor(_ times: Swift.String) -> Swift.Duration? {
            let fields = times.split(whereSeparator: \.isWhitespace).suffix(2).compactMap { Swift.Double($0) }
            guard fields.count == 2 else { return nil }
            return Swift.Int(exactly: ((fields[0] + fields[1]) * 1000).rounded()).map { .milliseconds($0) }
        }
    }
#endif
