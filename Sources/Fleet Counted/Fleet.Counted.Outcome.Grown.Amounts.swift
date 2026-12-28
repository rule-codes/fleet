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
        package static let floor = Self(size: 0, calls: 8, bytes: 512, instructions: 1024)

        package func isPastLinear(from small: Self) -> Swift.Bool {
            Self.isPastLinear(calls, from: small.calls, floor: Self.floor.calls)
                || Self.isPastLinear(bytes, from: small.bytes, floor: Self.floor.bytes)
                || Self.isPastLinear(instructions ?? 0, from: small.instructions ?? 0, floor: Self.floor.instructions ?? 0)
        }

        private static func isPastLinear(_ large: Swift.Int, from small: Swift.Int, floor: Swift.Int) -> Swift.Bool {
            let base = Swift.max(small, floor)
            return large > base * 2 + base / 2
        }
    }
#endif
