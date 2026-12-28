#if Command && !os(Windows)
    import Fleet

    extension Fleet.Shell.Script {
        struct Lexer {
            let language: Language
            var rest: Swift.ArraySlice<Swift.UInt8>

            init(_ text: Swift.String, language: Language) {
                self.init(rest: Swift.ArraySlice(text.utf8), language: language)
            }

            init(rest: Swift.ArraySlice<Swift.UInt8>, language: Language) {
                self.language = language
                self.rest = rest
            }
        }
    }

    extension Fleet.Shell.Script.Lexer {
        mutating func tokens() -> [Fleet.Shell.Script.Token] {
            var tokens: [Fleet.Shell.Script.Token] = []
            var depth = 0
            while let byte = rest.first {
                if byte == 0x0A {
                    if depth == 0 { tokens.append(.line) }
                    _ = rest.popFirst()
                } else if Self.isSpace(byte) {
                    rest = rest.drop(while: Self.isSpace)
                } else if byte == 0x5C, second == 0x0A {
                    rest = rest.dropFirst(2)
                } else if isComment(byte) {
                    comment(byte)
                } else if let text = text(byte) {
                    tokens.append(.text(text))
                } else if Self.isNumber(byte) {
                    tokens.append(number())
                } else if Self.isName(byte) {
                    tokens.append(.name(Self.text(taken(while: Self.isName))))
                } else {
                    if byte == 0x28 || byte == 0x5B { depth &+= 1 }
                    if byte == 0x29 || byte == 0x5D, depth > 0 { depth &-= 1 }
                    tokens.append(.symbol(Swift.Unicode.Scalar(byte)))
                    _ = rest.popFirst()
                }
            }
            return tokens
        }

        var second: Swift.UInt8? { rest.dropFirst().first }

        static func text(_ bytes: some Swift.Collection<Swift.UInt8>) -> Swift.String {
            Swift.String(decoding: bytes, as: Swift.UTF8.self)
        }

        mutating func taken(while isTaken: (Swift.UInt8) -> Swift.Bool) -> Swift.ArraySlice<Swift.UInt8> {
            let taken = rest.prefix(while: isTaken)
            rest = rest.dropFirst(taken.count)
            return taken
        }

        private static func isSpace(_ byte: Swift.UInt8) -> Swift.Bool { byte == 0x20 || byte == 0x09 || byte == 0x0D }

        private static func isNumber(_ byte: Swift.UInt8) -> Swift.Bool { (0x30...0x39).contains(byte) }

        private static func isName(_ byte: Swift.UInt8) -> Swift.Bool {
            (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte) || isNumber(byte) || byte == 0x5F || byte == 0x24 || byte == 0x40 || byte >= 0x80
        }

        private func isComment(_ byte: Swift.UInt8) -> Swift.Bool {
            language == .node ? byte == 0x2F && (second == 0x2F || second == 0x2A) : byte == 0x23
        }

        private mutating func comment(_ byte: Swift.UInt8) {
            guard byte == 0x2F, second == 0x2A else {
                rest = rest.drop { $0 != 0x0A }
                return
            }
            rest = rest.dropFirst(2)
            while let next = rest.first, !(next == 0x2A && second == 0x2F) { _ = rest.popFirst() }
            rest = rest.dropFirst(2)
        }

        private mutating func number() -> Fleet.Shell.Script.Token {
            .number(Swift.Int(Self.text(taken(while: Self.isNumber))).map { Swift.min($0, 1_000_000) } ?? 1_000_000)
        }
    }
#endif
