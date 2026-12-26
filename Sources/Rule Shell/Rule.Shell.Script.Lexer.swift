#if Command && !os(Windows)
    import Rule

    extension Rule.Shell.Script {
        struct Lexer {
            let bytes: [Swift.UInt8]
            let language: Language
            var position = 0
            var depth = 0

            init(_ text: Swift.String, language: Language) {
                self.bytes = Swift.Array(text.utf8)
                self.language = language
            }
        }
    }

    extension Rule.Shell.Script.Lexer {
        mutating func tokens() -> [Rule.Shell.Script.Token] {
            var tokens: [Rule.Shell.Script.Token] = []
            while let byte = byte() {
                if byte == 0x0A {
                    if depth == 0 { tokens.append(.line) }
                    position += 1
                } else if byte == 0x20 || byte == 0x09 || byte == 0x0D {
                    position += 1
                } else if byte == 0x5C, self.byte(1) == 0x0A {
                    position += 2
                } else if isComment(byte) {
                    comment(byte)
                } else if let text = text(byte) {
                    tokens.append(.text(text))
                } else if Self.isNumber(byte) {
                    tokens.append(number())
                } else if Self.isName(byte) {
                    tokens.append(.name(name()))
                } else {
                    if byte == 0x28 || byte == 0x5B { depth += 1 }
                    if byte == 0x29 || byte == 0x5D { depth = Swift.max(0, depth - 1) }
                    tokens.append(.symbol(byte))
                    position += 1
                }
            }
            return tokens
        }

        func byte(_ offset: Swift.Int = 0) -> Swift.UInt8? {
            position + offset < bytes.count ? bytes[position + offset] : nil
        }

        private static func isNumber(_ byte: Swift.UInt8) -> Swift.Bool { (0x30...0x39).contains(byte) }

        private static func isName(_ byte: Swift.UInt8) -> Swift.Bool {
            (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte) || isNumber(byte) || byte == 0x5F || byte == 0x24 || byte == 0x40 || byte >= 0x80
        }

        private func isComment(_ byte: Swift.UInt8) -> Swift.Bool {
            language == .node ? byte == 0x2F && (self.byte(1) == 0x2F || self.byte(1) == 0x2A) : byte == 0x23
        }

        private mutating func comment(_ byte: Swift.UInt8) {
            guard byte == 0x2F, self.byte(1) == 0x2A else {
                while let next = self.byte(), next != 0x0A { position += 1 }
                return
            }
            position += 2
            while let next = self.byte(), !(next == 0x2A && self.byte(1) == 0x2F) { position += 1 }
            position += 2
        }

        private mutating func number() -> Rule.Shell.Script.Token {
            var value = 0
            while let byte = byte(), Self.isNumber(byte) {
                value = Swift.min(value * 10 + Swift.Int(byte - 0x30), 1_000_000)
                position += 1
            }
            return .number(value)
        }

        private mutating func name() -> Swift.String {
            let start = position
            while let byte = byte(), Self.isName(byte) { position += 1 }
            return Swift.String(decoding: bytes[start..<position], as: Swift.UTF8.self)
        }
    }
#endif
