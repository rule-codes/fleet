#if Command
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Standard.Living {
        @Memberwise
        struct Heading {
            let rank: Swift.Substring
            let isNumbered: Swift.Bool
            var anchor: Swift.String?
            var title: Swift.String = ""
            var isFilled: Swift.Bool = false
            var grammar: Swift.String = ""
        }
    }

    extension Fleet.Standard.Living.Heading {
        var words: Swift.String { title.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

        var suggested: Swift.String {
            var anchor = ""
            for character in title {
                switch character {
                case " ", "\n", "<", ">", "[", "\\", "]", "^", "{", "|", "}", "%":
                    if !anchor.isEmpty, anchor.last != "-" { anchor.append("-") }

                case "\"", "?", "`": break
                default: anchor += character.isASCII ? character.lowercased() : Swift.String(character)
                }
            }
            if anchor.last == "-" { anchor.removeLast() }
            return anchor.isEmpty ? "blank-heading" : anchor
        }

        var rules: [(name: Swift.String, title: Swift.String)] {
            grammar.split(separator: "\n").compactMap { line in
                Fleet.Standard.Text.match(line, /(?<name>[A-Za-z][A-Za-z0-9\-]*)\s*=\/?\s+\S.*/).map { found in
                    (Swift.String(found.name), line.split(whereSeparator: \.isWhitespace).joined(separator: " "))
                }
            }
        }
    }
#endif
