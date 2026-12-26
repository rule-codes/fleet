#if Command && !os(Windows)
    import Rule

    extension Rule.Shell.Script.Lexer {
        mutating func text(_ first: Swift.UInt8) -> [Rule.Shell.Script.Token.Piece]? {
            var length = 0
            var isRaw = false
            var isFilled = language == .ruby && first == 0x22 || first == 0x60
            if language == .python {
                while length < 2, let byte = byte(length), [0x72, 0x66, 0x62, 0x75].contains(byte | 0x20) {
                    isRaw = isRaw || byte | 0x20 == 0x72
                    isFilled = isFilled || byte | 0x20 == 0x66
                    length += 1
                }
            }
            guard let quote = byte(length), quote == 0x22 || quote == 0x27 || (quote == 0x60 && language != .python) else { return nil }
            position += length + 1
            let isLong = language == .python && byte() == quote && byte(1) == quote
            if isLong { position += 2 }
            return pieces(quote, isLong: isLong, isRaw: isRaw, isFilled: isFilled)
        }

        private mutating func pieces(
            _ quote: Swift.UInt8,
            isLong: Swift.Bool,
            isRaw: Swift.Bool,
            isFilled: Swift.Bool
        ) -> [Rule.Shell.Script.Token.Piece] {
            var pieces: [Rule.Shell.Script.Token.Piece] = []
            var stated: [Swift.UInt8] = []
            while let next = byte() {
                if next == quote, !isLong || (byte(1) == quote && byte(2) == quote) {
                    position += isLong ? 3 : 1
                    break
                }
                if next == 0x0A, !isLong, quote != 0x60 { break }
                position += 1
                if next == 0x5C, let escaped = byte() {
                    position += 1
                    stated += Self.unescaped(escaped, isRaw: isRaw)
                } else if isFilled, let opening = opening(next) {
                    position += opening - 1
                    if !stated.isEmpty { pieces.append(.stated(Swift.String(decoding: stated, as: Swift.UTF8.self))) }
                    stated = []
                    pieces.append(.code(code()))
                } else {
                    if isFilled, language == .python, next == byte(), next == 0x7B || next == 0x7D { position += 1 }
                    stated.append(next)
                }
            }
            if !stated.isEmpty { pieces.append(.stated(Swift.String(decoding: stated, as: Swift.UTF8.self))) }
            return pieces
        }

        private static func unescaped(_ byte: Swift.UInt8, isRaw: Swift.Bool) -> [Swift.UInt8] {
            if isRaw { return [0x5C, byte] }
            switch byte {
            case 0x0A: return []
            case 0x6E: return [0x0A]
            case 0x74: return [0x09]
            default: return [byte]
            }
        }

        private func opening(_ byte: Swift.UInt8) -> Swift.Int? {
            switch language {
            case .python: byte == 0x7B && self.byte() != 0x7B ? 1 : nil
            case .ruby: byte == 0x23 && self.byte() == 0x7B ? 2 : nil
            case .node: byte == 0x24 && self.byte() == 0x7B ? 2 : nil
            }
        }

        private mutating func code() -> [Rule.Shell.Script.Token] {
            let start = position
            var depth = 1
            while let next = byte(), next != 0x0A || language != .python {
                if next == 0x7B { depth += 1 }
                if next == 0x7D { depth -= 1 }
                if depth == 0 { break }
                position += 1
            }
            var lexer = Self(Swift.String(decoding: bytes[start..<position], as: Swift.UTF8.self), language: language)
            if byte() == 0x7D { position += 1 }
            return lexer.tokens()
        }
    }
#endif
