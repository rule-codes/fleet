#if Command
    internal import Fleet

    extension Fleet.Standard.Text.Rule {
        enum Token: Hashable {
            case name(Swift.String)
            case literal
            case bar
            case slash
            case other
        }
    }

    extension Fleet.Standard.Text.Rule.Token {
        var reference: Swift.String? {
            if case .name(let name) = self { name.lowercased() } else { nil }
        }

        static func isCertain(_ tokens: [Self]) -> Swift.Bool {
            tokens != [.literal] && !tokens.allSatisfy { $0 == .bar || $0.reference != nil }
        }

        static func tokens(of text: Swift.Substring) -> [Self]? {
            var rest = text.drop(while: \.isWhitespace)
            var tokens: [Self] = []
            while let first = rest.first, first != ";" {
                guard let (token, end) = next(in: rest), token != .bar || tokens.last != .bar else { return nil }
                tokens.append(token)
                rest = rest[end...].drop(while: \.isWhitespace)
            }
            return tokens.isEmpty || text.contains(/;\s*$/) ? nil : tokens
        }

        private static func next(in text: Swift.Substring) -> (Self, Swift.Substring.Index)? {
            if let name = text.prefixMatch(of: /[A-Za-z][\w\-]*(?![\w\-(<])/) { return (.name(Swift.String(name.output)), name.range.upperBound) }
            if let literal = text.prefixMatch(of: /"[^"]*(?:"|$)/) { return (.literal, literal.range.upperBound) }
            if let value = text.prefixMatch(of: /%[sSiI]"[^"]*"|%[xdbXDB][0-9A-Fa-f]+(?:-[0-9A-Fa-f]+|(?:\.[0-9A-Fa-f]+)+)?/) { return (.other, value.range.upperBound) }
            if let prose = text.prefixMatch(of: /<(?!\s+\d|<)[^>]*(?:>|$)/) { return (.other, prose.range.upperBound) }
            if let count = text.prefixMatch(of: /(?!0x[0-9A-Fa-f])(?:\d*[*#]\d*(?=\s*[\w"<(\[%])|\d+(?=[A-Za-z<(\["%]))/) { return (.other, count.range.upperBound) }
            guard let mark = text.first, "/|()[]".contains(mark) else { return nil }
            return (mark == "|" ? .bar : mark == "/" ? .slash : .other, text.index(after: text.startIndex))
        }
    }
#endif
