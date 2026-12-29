#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Counted.Outcome.Grown {
        @Memberwise
        package struct Amounts: Sendable, Hashable {
            package let size: Swift.Int
            package let calls: Swift.Int
            package let bytes: Swift.Int
            package var instructions: Swift.Int? = nil
        }
    }

    extension Fleet.Counted.Outcome.Grown.Amounts {
        private static let floor = (calls: 8, bytes: 512, instructions: 1024)

        package func isPastLinear(from small: Fleet.Counted.Outcome.Grown.Amounts) -> Swift.Bool {
            Self.isPastLinear(calls, from: small.calls, floor: Self.floor.calls)
                || Self.isPastLinear(bytes, from: small.bytes, floor: Self.floor.bytes)
                || Self.isPastLinear(instructions ?? 0, from: small.instructions ?? 0, floor: Self.floor.instructions)
        }

        private static func isPastLinear(_ large: Swift.Int, from small: Swift.Int, floor: Swift.Int) -> Swift.Bool {
            large.multipliedFullWidth(by: 2) > Swift.max(small, floor).multipliedFullWidth(by: 5)
        }
    }
#endif
