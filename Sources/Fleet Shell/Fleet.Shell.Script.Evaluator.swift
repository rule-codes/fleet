#if Command && !os(Windows)
    import File_System
    import Fleet

    extension Fleet.Shell.Script {
        struct Evaluator {
            let tokens: [Token]
            let script: Fleet.Shell.Script
            let partners: [Swift.Int: Swift.Int]
            var names: [Swift.String: Value]
            var result = Found()

            init(tokens: [Token], script: Fleet.Shell.Script, names: [Swift.String: Value] = [:]) {
                self.tokens = tokens
                self.script = script
                self.names = names
                var partners: [Swift.Int: Swift.Int] = [:]
                var open: [Swift.Int] = []
                for (index, token) in tokens.enumerated() {
                    switch token {
                    case .symbol("("), .symbol("["), .symbol("{"): open.append(index)

                    case .symbol(")"), .symbol("]"), .symbol("}"):
                        if let start = open.popLast() {
                            partners[start] = index
                            partners[index] = start
                        }

                    default: continue
                    }
                }
                self.partners = partners
            }
        }
    }

    extension Fleet.Shell.Script.Evaluator {
        mutating func found() -> Fleet.Shell.Script.Found {
            for index in tokens.indices {
                guard case .name(let name) = tokens[index] else { continue }
                if name == "for" {
                    loop(index)
                } else if name == "def" || name == "function" {
                    parameters(index)
                } else if isAssigned(index) {
                    assign(name, index)
                } else {
                    write(name, index)
                }
            }
            let known = names.values.flatMap(\.texts).sorted()
            result.folders = [script.folder.description] + known.filter { !$0.isEmpty && !$0.hasSuffix(".swift") }
            result.guesses = tokens.compactMap(Self.guess) + (known + script.arguments).filter(Self.isSwift)
            return result
        }

        private static func guess(_ token: Fleet.Shell.Script.Token) -> Swift.String? {
            guard case .text(let pieces) = token, pieces.count == 1, case .stated(let text) = pieces[0], isSwift(text) else { return nil }
            return text
        }

        private static func isSwift(_ text: Swift.String) -> Swift.Bool {
            text.hasSuffix(".swift") && text.utf8.count > 6 && !text.contains { "*{\n".contains($0) }
        }

        func token(_ index: Swift.Int) -> Fleet.Shell.Script.Token? { index >= 0 && index < tokens.count ? tokens[index] : nil }

        func isToken(_ index: Swift.Int, _ character: Swift.Unicode.Scalar) -> Swift.Bool {
            guard index >= 0, index < tokens.count, case .symbol(let symbol) = tokens[index] else { return false }
            return symbol == character
        }

        func inside(_ open: Swift.Int) -> Swift.Range<Swift.Int>? {
            partners[open].flatMap { $0 > open ? span(open &+ 1, $0) : nil }
        }

        func span(_ start: Swift.Int, _ end: Swift.Int) -> Swift.Range<Swift.Int> { start < end ? start..<end : start..<start }

        func end(of index: Swift.Int, at isEnd: (Fleet.Shell.Script.Token) -> Swift.Bool) -> Swift.Int {
            var index = index
            while let token = token(index), !isEnd(token) {
                if case .symbol = token {
                    if let inside = inside(index) {
                        index = inside.upperBound
                    } else if partners[index] != nil {
                        return index
                    }
                }
                index &+= 1
            }
            return Swift.min(index, tokens.count)
        }

        private mutating func loop(_ index: Swift.Int) {
            var cursor = index &+ 1
            while let token = token(cursor), [.character("("), .name("const"), .name("let"), .name("var")].contains(token) { cursor &+= 1 }
            guard case .name(let name)? = token(cursor), [.name("in"), .name("of")].contains(token(cursor &+ 1)) else { return }
            let start = cursor &+ 2
            let end = end(of: start) { [.character(":"), .line, .character(";"), .name("do")].contains($0) }
            names[name] = value(span(start, end)).map { .init(texts: $0.texts, isList: false) }
        }

        private mutating func parameters(_ index: Swift.Int) {
            guard let open = [index &+ 1, index &+ 2].first(where: { isToken($0, "(") }), let inside = inside(open) else { return }
            for index in inside {
                if case .name(let name)? = token(index) { names[name] = nil }
            }
        }

        private func isAssigned(_ index: Swift.Int) -> Swift.Bool {
            let isAdded = isToken(index &+ 1, "+") && isToken(index &+ 2, "=")
            guard isAdded || isToken(index &+ 1, "=") else { return false }
            if !isAdded, [.character("="), .character(">"), .character("~")].contains(token(index &+ 2)) { return false }
            return isStart(index)
        }

        private func isStart(_ index: Swift.Int) -> Swift.Bool {
            switch token(index &- 1) {
            case .name(let word)?: ["const", "let", "var", "do", "then", "else", "begin"].contains(word)
            case let before?: [.line, .character(";"), .character("{"), .character("}"), .character(":")].contains(before)
            case nil: true
            }
        }

        private mutating func assign(_ name: Swift.String, _ index: Swift.Int) {
            let isAdded = isToken(index &+ 1, "+")
            let start = index &+ (isAdded ? 3 : 2)
            let end = end(of: start) { $0 == .line || $0 == .character(";") }
            var value = value(span(start, end))
            if isAdded { value = value.flatMap { value in names[name]?.joined(value, +) } }
            if case .name(let annotated)? = token(index &- 2), isToken(index &- 1, ":"), isStart(index &- 2) {
                names[annotated] = value
            } else {
                names[name] = value
            }
        }
    }
#endif
