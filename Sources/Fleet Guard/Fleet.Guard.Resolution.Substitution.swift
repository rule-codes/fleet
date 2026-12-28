#if Command && !os(Windows)
    import Fleet

    extension Fleet.Guard.Resolution {
        struct Substitution {
            let isStream: Swift.Bool

            init(tool: Swift.String) { self.isStream = tool != "perl" }
        }
    }

    extension Fleet.Guard.Resolution.Substitution {
        static func pins(in text: Swift.String) -> Swift.Int {
            ["revision:", "exact:", ".revision(", ".exact("].reduce(0) { $0 + text.ranges(of: $1).count }
        }

        func replacements(in script: Swift.String) -> [Swift.String] {
            guard !script.hasPrefix("-") else { return [] }
            var found: [Swift.String] = []
            var rest = script[...]
            while let first = rest.first {
                if first == "/" {
                    _ = Self.segment(&rest)
                } else if first.isLetter {
                    let word = rest.prefix { $0.isLetter || $0 == "_" }
                    rest = rest.dropFirst(word.count)
                    if word == "s", let next = rest.first, !next.isWhitespace, !next.isNumber, next != "=", next != ";" {
                        found.append(Self.replacement(&rest))
                    } else if isStream, ["a", "i", "c"].contains(word) {
                        found.append(Swift.String(rest))
                        rest = ""
                    }
                } else {
                    rest = rest.dropFirst()
                }
            }
            return found
        }

        private static func replacement(_ rest: inout Swift.Substring) -> Swift.String {
            let opening = rest.first
            _ = segment(&rest)
            guard let opening, partners[opening] != nil else {
                return segment(&rest, closing: opening)
            }
            rest = rest.drop(while: \.isWhitespace)
            return segment(&rest)
        }

        private static let partners: [Swift.Character: Swift.Character] = ["{": "}", "(": ")", "[": "]", "<": ">"]

        private static func segment(_ rest: inout Swift.Substring) -> Swift.String {
            guard let opening = rest.popFirst() else { return "" }
            return segment(&rest, closing: partners[opening] ?? opening, opening: opening)
        }

        private static func segment(
            _ rest: inout Swift.Substring,
            closing: Swift.Character?,
            opening: Swift.Character? = nil
        ) -> Swift.String {
            var text = ""
            var depth = 1
            while let next = rest.popFirst() {
                if next == "\\", let escaped = rest.popFirst() {
                    text.append(escaped)
                    continue
                }
                if next == closing { depth -= 1 } else if next == opening { depth += 1 }
                if depth == 0 { break }
                text.append(next)
            }
            return text
        }
    }
#endif
