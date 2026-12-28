#if Command && !os(Windows)
    import Fleet

    extension Fleet.Shell.Script.Lexer {
        mutating func text(_ first: Swift.UInt8) -> [Fleet.Shell.Script.Token.Piece]? {
            let hasLetters = language == .python && Self.isLetter(first)
            guard hasLetters ? second.map({ isQuote($0) || Self.isLetter($0) }) == true : isQuote(first) else { return nil }
            let letters = hasLetters ? rest.prefix(2).prefix(while: Self.isLetter) : []
            var quoted = rest.dropFirst(letters.count)
            guard let quote = quoted.popFirst(), isQuote(quote) else { return nil }
            rest = quoted
            let isLong = language == .python && rest.first == quote && second == quote
            if isLong { rest = rest.dropFirst(2) }
            let isFilled = letters.contains { $0 | 0x20 == 0x66 } || language == .ruby && first == 0x22 || first == 0x60
            return pieces(quote, isLong: isLong, isRaw: letters.contains { $0 | 0x20 == 0x72 }, isFilled: isFilled)
        }

        private mutating func pieces(
            _ quote: Swift.UInt8,
            isLong: Swift.Bool,
            isRaw: Swift.Bool,
            isFilled: Swift.Bool
        ) -> [Fleet.Shell.Script.Token.Piece] {
            var pieces: [Fleet.Shell.Script.Token.Piece] = []
            var stated: [Swift.UInt8] = []
            while true {
                stated += taken { $0 != quote && $0 != 0x5C && $0 != 0x0A && !(isFilled && Self.isMark($0)) }
                guard let next = rest.first else { break }
                if next == quote, !isLong || rest.starts(with: [quote, quote, quote]) {
                    rest = rest.dropFirst(isLong ? 3 : 1)
                    break
                }
                if next == 0x0A, !isLong, quote != 0x60 { break }
                _ = rest.popFirst()
                if next == 0x5C, let escaped = rest.first {
                    _ = rest.popFirst()
                    stated += Self.unescaped(escaped, isRaw: isRaw)
                } else if isFilled, isOpening(next) {
                    if language != .python { _ = rest.popFirst() }
                    if !stated.isEmpty { pieces.append(.stated(Self.text(stated))) }
                    stated = []
                    pieces.append(.code(code()))
                } else {
                    if isFilled, language == .python, next == rest.first, next == 0x7B || next == 0x7D { _ = rest.popFirst() }
                    stated.append(next)
                }
            }
            if !stated.isEmpty { pieces.append(.stated(Self.text(stated))) }
            return pieces
        }

        private static func isLetter(_ byte: Swift.UInt8) -> Swift.Bool {
            let letter = byte | 0x20
            return letter == 0x72 || letter == 0x66 || letter == 0x62 || letter == 0x75
        }

        private func isQuote(_ byte: Swift.UInt8) -> Swift.Bool { byte == 0x22 || byte == 0x27 || (byte == 0x60 && language != .python) }

        private static func isMark(_ byte: Swift.UInt8) -> Swift.Bool { byte == 0x7B || byte == 0x7D || byte == 0x23 || byte == 0x24 }

        private static func unescaped(_ byte: Swift.UInt8, isRaw: Swift.Bool) -> [Swift.UInt8] {
            if isRaw { return [0x5C, byte] }
            switch byte {
            case 0x0A: return []
            case 0x6E: return [0x0A]
            case 0x74: return [0x09]
            default: return [byte]
            }
        }

        private func isOpening(_ byte: Swift.UInt8) -> Swift.Bool {
            switch language {
            case .python: byte == 0x7B && rest.first != 0x7B
            case .ruby: byte == 0x23 && rest.first == 0x7B
            case .node: byte == 0x24 && rest.first == 0x7B
            }
        }

        private mutating func code() -> [Fleet.Shell.Script.Token] {
            var depth = 1
            let isLine = language == .python
            let code = taken { next in
                if next == 0x0A, isLine { return false }
                if next == 0x7B { depth &+= 1 }
                if next == 0x7D { depth &-= 1 }
                return depth != 0
            }
            if rest.first == 0x7D { _ = rest.popFirst() }
            var lexer = Self(rest: code, language: language)
            return lexer.tokens()
        }
    }
#endif
