#if Command
    internal import Fleet

    extension Fleet.Trap.Listing {
        struct Lenders {
            private var named: [[Swift.UInt8]: [Swift.Int]] = [:]
            private var starts: [[Swift.UInt8]: [(whole: [Swift.UInt8], shape: Swift.Int)]] = [:]
            private var known: [Swift.String: Swift.Set<Swift.Int>] = [:]

            init() {}
        }
    }

    extension Fleet.Trap.Listing.Lenders {
        private static var width: Swift.Int { 4 }

        mutating func add(_ shape: Swift.Int, name: Swift.String, usr: Swift.String) {
            named[Swift.Array(name.utf8), default: []].append(shape)
            let whole = Swift.Array(usr.utf8.dropFirst(2))
            starts[Swift.Array(whole.prefix(Self.width)), default: []].append((whole, shape))
        }

        mutating func shapes(in type: Swift.String) -> Swift.Set<Swift.Int> {
            if let shapes = known[type] { return shapes }
            var shapes: Swift.Set<Swift.Int> = []
            var rest = Swift.ArraySlice(type.utf8)
            while let first = rest.first {
                for width in 1...Self.width where width <= rest.count {
                    for one in Fleet.Trap.every(Swift.Array(rest.prefix(width)), of: starts) where rest.starts(with: one.whole) { shapes.insert(one.shape) }
                }
                if (0x31...0x39).contains(first) {
                    let digits = rest.prefix { (0x30...0x39).contains($0) }
                    let after = rest.dropFirst(digits.count)
                    if let count = Swift.Int(Swift.String(decoding: digits, as: Swift.UTF8.self)), (0..<after.count).contains(count),
                        let kind = after.dropFirst(count).first, [0x56, 0x4F, 0x43].contains(kind)
                    {
                        shapes.formUnion(Fleet.Trap.every(Swift.Array(after.prefix(count)), of: named))
                    }
                }
                rest = rest.dropFirst()
            }
            known[type] = shapes
            return shapes
        }
    }
#endif
