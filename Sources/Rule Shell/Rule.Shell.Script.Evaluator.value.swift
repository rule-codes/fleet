#if Command && !os(Windows)
    import Rule

    extension Rule.Shell.Script.Evaluator {
        func value(_ range: Swift.Range<Swift.Int>) -> Rule.Shell.Script.Value? {
            var cursor = range.lowerBound
            skip(&cursor, range.upperBound)
            guard let value = sum(&cursor, range.upperBound) else { return nil }
            skip(&cursor, range.upperBound)
            return cursor == range.upperBound ? value : nil
        }

        private func skip(_ cursor: inout Swift.Int, _ end: Swift.Int) {
            while cursor < end, [.line, .name("await"), .name("new")].contains(tokens[cursor]) { cursor += 1 }
        }

        private func sum(_ cursor: inout Swift.Int, _ end: Swift.Int) -> Rule.Shell.Script.Value? {
            guard var left = term(&cursor, end) else { return nil }
            while cursor < end, tokens[cursor] == .character("+") || tokens[cursor] == .character("/") {
                let isSum = tokens[cursor] == .character("+")
                cursor += 1
                skip(&cursor, end)
                guard let right = term(&cursor, end), let joined = left.joined(right, isSum ? (+) : Rule.Shell.Script.Value.path) else { return nil }
                left = joined
            }
            return left
        }

        private func term(_ cursor: inout Swift.Int, _ end: Swift.Int) -> Rule.Shell.Script.Value? {
            guard cursor < end else { return nil }
            var value: Rule.Shell.Script.Value?
            var chain: Swift.String?
            switch tokens[cursor] {
            case .text(let pieces):
                value = rendered(pieces)
                cursor += 1
                while cursor < end, case .text(let more) = tokens[cursor] {
                    value = value.flatMap { value in rendered(more).flatMap { value.joined($0, +) } }
                    cursor += 1
                }

            case .name(let name):
                value = names[name]
                if value == nil { chain = name }
                cursor += 1

            case .symbol(let opening) where opening == 0x28 || opening == 0x5B:
                guard let close = partners[cursor], close > cursor, close < end else { return nil }
                value = group(cursor + 1..<close, isList: opening == 0x5B)
                cursor = close + 1

            default: return nil
            }
            while cursor < end, extend(&value, &chain, &cursor, end) {}
            return value ?? listed(chain)
        }

        private func group(_ range: Swift.Range<Swift.Int>, isList: Swift.Bool) -> Rule.Shell.Script.Value? {
            let parts = parts(range)
            if !isList, parts.count == 1 { return value(range) }
            let values = parts.compactMap { value($0) }
            return values.count == parts.count ? .init(texts: values.flatMap(\.texts), isList: true) : nil
        }

        private func rendered(_ pieces: [Rule.Shell.Script.Token.Piece]) -> Rule.Shell.Script.Value? {
            var value = Rule.Shell.Script.Value("")
            for piece in pieces {
                let next: Rule.Shell.Script.Value? =
                    switch piece {
                    case .stated(let text): .init(text)
                    case .code(let tokens): Self(tokens: tokens, script: script, names: names).value(tokens.indices)
                    }
                guard let next, let joined = value.joined(next, +) else { return nil }
                value = joined
            }
            return value
        }

        func listed(_ chain: Swift.String?) -> Rule.Shell.Script.Value? {
            guard let chain, ["sys.argv", "argv", "process.argv", "ARGV"].contains(chain) else { return nil }
            return .init(texts: script.arguments, isList: true)
        }

        func parts(_ range: Swift.Range<Swift.Int>) -> [Swift.Range<Swift.Int>] {
            var parts: [Swift.Range<Swift.Int>] = []
            var start = range.lowerBound
            while start < range.upperBound {
                let end = Swift.max(start, Swift.min(end(of: start) { $0 == .character(",") }, range.upperBound))
                if tokens[start..<end].contains(where: { $0 != .line }) { parts.append(start..<end) }
                start = end + 1
            }
            return parts
        }
    }
#endif
