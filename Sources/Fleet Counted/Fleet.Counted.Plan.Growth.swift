#if Command
    internal import Product_Macro
    package import Fleet

    extension Fleet.Counted.Plan {
        @Memberwise
        package struct Growth: Sendable, Hashable {
            package let test: Swift.String
            package let declaration: Swift.String
            package var sizes: [Written]
            package var input: Swift.Int? = nil
            package var inputs: Swift.Int = 1
        }
    }

    extension Fleet.Counted.Plan.Growth {
        package var uses: [Swift.String] {
            var seen: Swift.Set<Swift.String> = []
            return sizes.flatMap(\.uses).filter { seen.insert($0).inserted }
        }

        package mutating func keep(first count: Swift.Int) -> Swift.Bool {
            guard count > 1, count < sizes.count else { return false }
            sizes = Swift.Array(sizes.prefix(count))
            return true
        }
    }
#endif
