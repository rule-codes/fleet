#if Command
    internal import Fleet

    extension Fleet.Standard.Text {
        struct Rule {
            let name: Swift.String
            let title: Swift.String
            let isCertain: Swift.Bool
            let references: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Standard.Text.Rule {
        static let core: Swift.Set<Swift.String> = [
            "alpha", "bit", "char", "cr", "crlf", "ctl", "digit", "dquote", "hexdig", "htab", "lf", "lwsp", "octet", "sp", "vchar", "wsp",
        ]

        var key: Swift.String { name.lowercased() }

        init?(at index: Swift.Int, of lines: [Swift.Substring]) {
            guard
                lines[index].contains("="),
                let found = Fleet.Standard.Text.match(
                    lines[index],
                    /(?<indent>\s*)(?:<(?<quoted>[A-Za-z][A-Za-z0-9\-]*)>\s*(?:::)?=|(?<plain>[A-Za-z][A-Za-z0-9\-]*)\s*=)(?<more>\/?)(?:\s+(?<body>\S.*)|\s*)/
                ),
                let name = found.quoted ?? found.plain
            else { return nil }
            var rest = lines[(index + 1)...].prefix { line in
                line.prefix(while: \.isWhitespace).count > found.indent.count && line.contains { !$0.isWhitespace }
            }
            guard let body = found.body ?? rest.popFirst(), let tokens = Token.tokens(of: body), ![.bar, .slash].contains(tokens.first) else { return nil }
            let isAlternative = rest.first?.contains(/^\s*[\/|](?![\/|])/) == true
            self.name = Swift.String(name)
            self.title = ([lines[index]] + (found.body == nil ? [body] : []))
                .flatMap { $0.split(whereSeparator: \.isWhitespace) }
                .joined(separator: " ")
            self.isCertain = !found.more.isEmpty || isAlternative || Token.isCertain(tokens) || (tokens.count == 1 && name.contains("-"))
            self.references = Swift.Set((tokens + rest.flatMap { Token.tokens(of: $0) ?? [] }).compactMap(\.reference))
        }

        static func rules(in lines: [Swift.Substring]) -> [Self] {
            let read = lines.indices.compactMap { Self(at: $0, of: lines) }
            var linked = read.filter(\.isCertain)
            var count = 0
            while linked.count > count {
                count = linked.count
                let known = core.union(linked.map(\.key))
                let used = Swift.Set(linked.flatMap(\.references))
                linked = read.filter { $0.isCertain || used.contains($0.key) || !known.isDisjoint(with: $0.references) }
            }
            var seen: Swift.Set<Swift.String> = []
            return linked.filter { seen.insert($0.key).inserted }
        }
    }
#endif
