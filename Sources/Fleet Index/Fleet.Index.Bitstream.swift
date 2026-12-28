#if Command
    package import Fleet

    extension Fleet.Index {
        struct Bitstream {
            let bytes: [Swift.UInt8]
            var position: Swift.UInt64 = 32
            var shared: [Swift.UInt64: [[Operand]]] = [:]
            var entries: [Entry] = []

            init(_ bytes: [Swift.UInt8]) {
                self.bytes = bytes
            }
        }
    }

    extension Fleet.Index.Bitstream {
        mutating func read() throws(Fleet.Index.Error) {
            try read(block: .max, width: 2, end: end, operands: [])
        }

        private var end: Swift.UInt64 { Swift.UInt64(bytes.count) &* 8 }

        private mutating func read(
            block: Swift.UInt64,
            width: Swift.UInt64,
            end: Swift.UInt64,
            operands inherited: [[Operand]]
        ) throws(Fleet.Index.Error) {
            var abbreviations = inherited
            var described: Swift.UInt64?
            while position &+ width <= end {
                let code = try fixed(width)
                switch code {
                case 0:
                    try align()
                    return

                case 1:
                    let inner = try variable(8)
                    let width = try variable(4)
                    try align()
                    let words = try fixed(32)
                    let inside = position &+ words &* 32
                    guard width >= 2, width <= 32, inside <= end else { throw .malformed }
                    try read(block: inner, width: width, end: inside, operands: shared[inner] ?? [])

                case 2:
                    let operands = try abbreviation()
                    if block == 0 {
                        guard let described else { throw .malformed }
                        shared[described, default: []].append(operands)
                    } else {
                        abbreviations.append(operands)
                    }

                case 3:
                    let code = try variable(6)
                    let count = try variable(6)
                    var values: [Swift.UInt64] = []
                    for _ in 0..<(try bounded(count)) { values.append(try variable(6)) }
                    if block == 0 {
                        if code == 1 { described = values.first }
                    } else {
                        entries.append(.init(block: block, code: code, values: values, blob: []))
                    }

                default:
                    entries.append(try entry(in: block, as: try Fleet.Index.numbered(code &- 3, of: abbreviations)))
                }
            }
        }

        private mutating func entry(in block: Swift.UInt64, as operands: [Operand]) throws(Fleet.Index.Error) -> Fleet.Index.Entry {
            var values: [Swift.UInt64] = []
            var blob: Swift.ArraySlice<Swift.UInt8> = []
            var index = 0
            while index < operands.count {
                switch operands[index] {
                case .array:
                    index += 1
                    guard index < operands.count else { throw .malformed }
                    for _ in 0..<(try bounded(try variable(6))) { values.append(try scalar(operands[index])) }

                case .blob:
                    let count = try bounded(try variable(6))
                    try align()
                    blob = try Fleet.Index.part(of: bytes[...], from: position / 8, count: count)
                    position &+= count &* 8
                    try align()

                case .literal, .fixed, .variable:
                    values.append(try scalar(operands[index]))
                }
                index += 1
            }
            guard let code = values.first else { throw .malformed }
            return .init(block: block, code: code, values: Swift.Array(values.dropFirst()), blob: blob)
        }

        private mutating func abbreviation() throws(Fleet.Index.Error) -> [Operand] {
            var operands: [Operand] = []
            for _ in 0..<(try bounded(try variable(5))) {
                if try fixed(1) == 1 {
                    operands.append(.literal(try variable(8)))
                    continue
                }
                switch try fixed(3) {
                case 1: operands.append(.fixed(try variable(5)))
                case 2: operands.append(.variable(try variable(5)))
                case 3: operands.append(.array)
                case 5: operands.append(.blob)
                default: throw .malformed
                }
            }
            return operands
        }

        private mutating func scalar(_ operand: Operand) throws(Fleet.Index.Error) -> Swift.UInt64 {
            switch operand {
            case .literal(let value): return value
            case .fixed(let width): return try fixed(width)
            case .variable(let width): return width == 0 ? 0 : try variable(width)
            case .array, .blob: throw .malformed
            }
        }

        private func bounded(_ count: Swift.UInt64) throws(Fleet.Index.Error) -> Swift.UInt64 {
            guard count <= end else { throw .malformed }
            return count
        }

        private mutating func align() throws(Fleet.Index.Error) {
            position = (position &+ 31) & ~31
            guard position <= end else { throw .malformed }
        }

        private mutating func fixed(_ width: Swift.UInt64) throws(Fleet.Index.Error) -> Swift.UInt64 {
            guard width <= 64 else { throw .malformed }
            var value: Swift.UInt64 = 0
            var taken: Swift.UInt64 = 0
            while taken < width {
                let offset = position & 7
                let count = Swift.min(8 &- offset, width &- taken)
                let place = Swift.Int(truncatingIfNeeded: position >> 3)
                guard place >= 0, place < bytes.count else { throw .malformed }
                value |= (Swift.UInt64(bytes[place]) >> offset & ((1 << count) &- 1)) << taken
                taken &+= count
                position &+= count
            }
            return value
        }

        private mutating func variable(_ width: Swift.UInt64) throws(Fleet.Index.Error) -> Swift.UInt64 {
            guard width >= 2 else { throw .malformed }
            let more: Swift.UInt64 = 1 << (width &- 1)
            var value: Swift.UInt64 = 0
            var shift: Swift.UInt64 = 0
            while true {
                let chunk = try fixed(width)
                value |= (chunk & (more &- 1)) << shift
                guard chunk & more != 0 else { return value }
                shift &+= width &- 1
                guard shift < 64 else { throw .malformed }
            }
        }
    }
#endif
