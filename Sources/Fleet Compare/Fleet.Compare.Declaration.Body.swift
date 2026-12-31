#if Command
    package import Fleet

    extension Fleet.Compare.Declaration {
        package struct Body: Sendable, Hashable {
            package let words: [Swift.String]
            package let condition: [Swift.String]
            package let signature: [Swift.String]

            package init(words: [Swift.String] = [], condition: [Swift.String] = [], signature: [Swift.String] = []) {
                self.words = words
                self.condition = condition
                self.signature = signature
            }
        }
    }

    extension Fleet.Compare.Declaration.Body {
        package static var floor: Swift.Int { 40 }

        package var isWhole: Swift.Bool { words.count >= Self.floor }

        package var platforms: Swift.Set<Swift.Substring> {
            Swift.Set(condition.flatMap { $0.split(separator: "os(", omittingEmptySubsequences: false).dropFirst().map { $0.prefix { $0 != ")" } } })
        }

        package func excludes(_ other: Fleet.Compare.Declaration.Body) -> Swift.Bool {
            let own = platforms
            let theirs = other.platforms
            return !own.isEmpty && !theirs.isEmpty && own.isDisjoint(with: theirs)
        }
    }
#endif
