#if Command && !os(Windows)
    import Fleet

    extension Fleet.Shell.Script.Evaluator {
        func value(_ range: Swift.Range<Swift.Int>) -> Fleet.Shell.Script.Value? {
            var cursor = range.lowerBound
            skip(&cursor, range.upperBound)
            guard let value = sum(&cursor, range.upperBound) else { return nil }
            skip(&cursor, range.upperBound)
            return cursor == range.upperBound ? value : nil
        }

        private func skip(_ cursor: inout Swift.Int, _ end: Swift.Int) {
            while cursor < end, [.line, .name("await"), .name("new")].contains(token(cursor)) { cursor &+= 1 }
        }

        private func sum(_ cursor: inout Swift.Int, _ end: Swift.Int) -> Fleet.Shell.Script.Value? {
            guard var left = term(&cursor, end) else { return nil }
            while cursor < end, isToken(cursor, "+") || isToken(cursor, "/") {
                let isSum = isToken(cursor, "+")
                cursor &+= 1
                skip(&cursor, end)
                guard let right = term(&cursor, end), let joined = left.joined(right, isSum ? (+) : Fleet.Shell.Script.Value.path) else { return nil }
                left = joined
            }
            return left
        }

        private func term(_ cursor: inout Swift.Int, _ end: Swift.Int) -> Fleet.Shell.Script.Value? {
            var value: Fleet.Shell.Script.Value?
            var chain: Swift.String?
            switch token(cursor) {
            case .text(let pieces)?:
                value = rendered(pieces)
                cursor &+= 1
                while cursor < end, case .text(let more)? = token(cursor) {
                    value = value.flatMap { value in rendered(more).flatMap { value.joined($0, +) } }
                    cursor &+= 1
                }

            case .name(let name)?:
                value = names[name]
                if value == nil { chain = name }
                cursor &+= 1

            case .symbol(let opening)? where opening == "(" || opening == "[":
                guard let inside = inside(cursor) else { return nil }
                value = group(inside, isList: opening == "[")
                cursor = inside.upperBound &+ 1

            default: return nil
            }
            while cursor < end, extend(&value, &chain, &cursor, end) {}
            return value ?? listed(chain)
        }

        private func group(_ range: Swift.Range<Swift.Int>, isList: Swift.Bool) -> Fleet.Shell.Script.Value? {
            let parts = parts(range)
            if !isList, parts.count == 1 { return value(range) }
            let values = parts.compactMap { value($0) }
            return values.count == parts.count ? .init(texts: values.flatMap(\.texts), isList: true) : nil
        }

        private func rendered(_ pieces: [Fleet.Shell.Script.Token.Piece]) -> Fleet.Shell.Script.Value? {
            var value = Fleet.Shell.Script.Value("")
            for piece in pieces {
                let next: Fleet.Shell.Script.Value? =
                    switch piece {
                    case .stated(let text): .init(text)
                    case .code(let tokens): Self(tokens: tokens, script: script, names: names).value(tokens.indices)
                    }
                guard let next, let joined = value.joined(next, +) else { return nil }
                value = joined
            }
            return value
        }

        func listed(_ chain: Swift.String?) -> Fleet.Shell.Script.Value? {
            guard let chain, ["sys.argv", "argv", "process.argv", "ARGV"].contains(chain) else { return nil }
            return .init(texts: script.arguments, isList: true)
        }

        func parts(_ range: Swift.Range<Swift.Int>) -> [Swift.Range<Swift.Int>] {
            var parts: [Swift.Range<Swift.Int>] = []
            var start = range.lowerBound
            while start < range.upperBound {
                let part = span(start, Swift.min(end(of: start) { $0 == .character(",") }, range.upperBound))
                if part.contains(where: { token($0) != .line }) { parts.append(part) }
                start = part.upperBound &+ 1
            }
            return parts
        }
    }
#endif
