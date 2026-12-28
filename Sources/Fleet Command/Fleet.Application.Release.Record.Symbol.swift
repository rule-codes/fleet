#if Command
    import Fleet

    extension Fleet.Application.Release.Record {
        struct Symbol: Swift.Sendable {
            let module: Swift.String
            let kind: Swift.String
            let name: Swift.String
            let declaration: Swift.String
            let conformances: [Swift.String]
        }
    }

    extension Fleet.Application.Release.Record.Symbol {
        var path: [Swift.String] {
            Swift.String(name.prefix { $0 != "(" }).split(separator: ".").map(Swift.String.init)
        }

        var generics: Swift.Set<Swift.String> {
            guard let open = declaration.firstIndex(of: "<"), !declaration[..<open].contains("("), !declaration[..<open].contains(":") else { return [] }
            let list = declaration[declaration.index(after: open)...].prefix { $0 != ">" }
            return Swift.Set(
                list.split(separator: ",").compactMap { part in
                    part.split(separator: ":").first?.split(separator: " ").last.map(Swift.String.init)
                }
            )
        }

        var chains: [[Swift.String]] {
            var chains: [[Swift.String]] = []
            var chain: [Swift.String] = []
            var word = ""
            var isQuoted = false
            var isMember = false
            func ends() {
                if !word.isEmpty { chain.append(word) }
                word = ""
            }
            func closes() {
                ends()
                if !isMember, let first = chain.first?.first, first.isUppercase { chains.append(chain) }
                chain = []
                isMember = false
            }
            for character in declaration {
                if character == "\"" { isQuoted = !isQuoted }
                if isQuoted || character == "`" { continue }
                if character.isLetter || character.isNumber || character == "_" {
                    word.append(character)
                } else if character == "." {
                    if word.isEmpty, chain.isEmpty { isMember = true }
                    ends()
                } else {
                    closes()
                }
            }
            closes()
            return chains
        }
    }
#endif
