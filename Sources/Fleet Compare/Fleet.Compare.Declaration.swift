#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Compare {
        @Memberwise
        package struct Declaration: Sendable, Hashable {
            package let owner: [Swift.String]
            package let name: Swift.String
            package let labels: [Swift.String]
            @Default([])
            package let types: [Swift.String]
            @Default("")
            package let result: Swift.String
            @Default(Kind.function)
            package let kind: Kind
            @Default(1)
            package let line: Swift.Int
            @Default(0)
            package let length: Swift.Int
            @Default(References())
            package let references: References
            @Default(Body())
            package let body: Body
            @Default(false)
            package let isPublic: Swift.Bool
            @Default(false)
            package let isShared: Swift.Bool
        }
    }

    extension Fleet.Compare.Declaration {
        package static var lines: Swift.Int { 3 }

        package var key: Swift.String {
            (owner + [name]).joined(separator: ".") + "(" + labels.joined(separator: ":") + ")" + types.joined(separator: ",")
        }

        package func repeats(_ other: Fleet.Compare.Declaration) -> Swift.Bool {
            body.isWhole && other.isPublic && kind == other.kind && name == other.name && labels == other.labels
                && types == other.types && result == other.result && body.signature == other.body.signature
                && body.words == other.body.words && !body.excludes(other.body)
                && (isShared || kind == .initializer || owner.isEmpty || owner.last == other.owner.last)
        }

        package var signature: Swift.String {
            guard kind != .property else { return name }
            return name + "(" + labels.map { $0 + ":" }.joined() + ")"
        }

        package var words: [Swift.String] {
            let parts: [Swift.String] =
                switch kind {
                case .initializer: [owner.last ?? ""] + labels
                case .function, .property: [name]
                }
            var seen: Swift.Set<Swift.String> = []
            return parts.flatMap(Self.split).filter { $0.count > 1 && !Self.empty.contains($0) && seen.insert($0).inserted }
        }

        static let empty: Swift.Set<Swift.String> = [
            "an", "and", "as", "at", "by", "for", "from", "in", "init", "into", "is", "of", "on", "the", "to", "using", "with",
        ]

        package static func split(_ name: Swift.String) -> [Swift.String] {
            var words: [Swift.String] = []
            var word = ""
            let characters = Swift.Array(name)
            for (index, character) in characters.enumerated() {
                guard character.isLetter || character.isNumber else {
                    words.append(word)
                    word = ""
                    continue
                }
                if character.isUppercase, !word.isEmpty {
                    let after = index + 1 < characters.count && characters[index + 1].isLowercase
                    if word.last?.isUppercase != true || after {
                        words.append(word)
                        word = ""
                    }
                }
                word.append(character)
            }
            words.append(word)
            return words.filter { !$0.isEmpty }.map { $0.lowercased() }
        }
    }
#endif
