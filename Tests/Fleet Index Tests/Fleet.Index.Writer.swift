#if Command
    import Fleet
    import Fleet_Index

    extension Fleet.Index {
        struct Writer {
            private var bytes: [Swift.UInt8]
            private var free = 0
            private var width = 2

            init(signature: Swift.String) {
                self.bytes = Swift.Array(signature.utf8)
            }
        }
    }

    extension Fleet.Index.Writer {
        static func written(_ signature: Swift.String, _ body: (inout Self) -> Void) -> [Swift.UInt8] {
            var writer = Self(signature: signature)
            body(&writer)
            writer.align()
            return writer.bytes
        }

        mutating func fixed(_ value: Swift.UInt64, _ width: Swift.Int) {
            for bit in 0..<width {
                if free == 0 {
                    bytes.append(0)
                    free = 8
                }
                if value >> Swift.UInt64(bit) & 1 == 1 { bytes[bytes.endIndex - 1] |= 1 << Swift.UInt8(8 - free) }
                free -= 1
            }
        }

        mutating func variable(_ value: Swift.UInt64, _ width: Swift.Int) {
            let more: Swift.UInt64 = 1 << Swift.UInt64(width - 1)
            var rest = value
            while rest >= more {
                fixed(rest % more | more, width)
                rest /= more
            }
            fixed(rest, width)
        }

        mutating func align() {
            free = 0
            while !bytes.count.isMultiple(of: 4) { bytes.append(0) }
        }

        mutating func block(_ block: Swift.UInt64, width inner: Swift.Int = 4, _ body: (inout Self) -> Void) {
            fixed(1, width)
            variable(block, 8)
            variable(Swift.UInt64(inner), 4)
            align()
            let start = bytes.count
            bytes += [0, 0, 0, 0]
            let outer = width
            width = inner
            body(&self)
            fixed(0, inner)
            align()
            width = outer
            let words = Swift.UInt32((bytes.count - start) / 4 - 1)
            for index in 0..<4 { bytes[start + index] = Swift.UInt8(truncatingIfNeeded: words >> Swift.UInt32(8 * index)) }
        }

        mutating func record(_ code: Swift.UInt64, _ values: [Swift.UInt64]) {
            fixed(3, width)
            variable(code, 6)
            variable(Swift.UInt64(values.count), 6)
            for value in values { variable(value, 6) }
        }

        mutating func abbreviation(_ operands: [Operand]) {
            fixed(2, width)
            variable(Swift.UInt64(operands.count), 5)
            for operand in operands {
                switch operand {
                case .literal(let value):
                    fixed(1, 1)
                    variable(value, 8)

                case .coded(let encoding, let width):
                    fixed(0, 1)
                    fixed(encoding, 3)
                    if let width { variable(width, 5) }
                }
            }
        }

        mutating func use(_ abbreviation: Swift.UInt64) { fixed(4 + abbreviation, width) }

        mutating func blob(_ text: Swift.String) {
            variable(Swift.UInt64(text.utf8.count), 6)
            align()
            bytes += text.utf8
            align()
        }
    }
#endif
