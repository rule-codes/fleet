#if Command
    public import Fleet

    extension Fleet.Repository.Policy {
        public enum Quotation {}
    }

    extension Fleet.Repository.Policy.Quotation {
        static let bodies: Swift.Set<Swift.String> = ["fido", "iec", "ieee", "iso", "itu", "nen", "smpte"]

        static let limit = 10

        public static func covers(_ repository: Fleet::Fleet.Repository.Slug) -> Swift.Bool {
            let name = repository.name
            return name.contains("-") && bodies.contains(Swift.String(name.prefix { $0 != "-" }))
        }

        public static func found(in text: Swift.String) -> [Swift.String] {
            let quoted = Fleet.Repository.Policy.Prose.paragraphs(of: text).flatMap { paragraph -> [Swift.Substring] in
                if paragraph.hasPrefix(">") { return [paragraph[...]] }
                let pieces: [Swift.Substring] = paragraph.split(separator: "\"", omittingEmptySubsequences: false)
                let straight = pieces.dropLast().enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\.element)
                let opened: [Swift.Substring] = paragraph.split(separator: "“", omittingEmptySubsequences: false)
                let curly = opened.dropFirst().compactMap { after -> Swift.Substring? in
                    let quoted = after.prefix { $0 != "”" }
                    return quoted.endIndex == after.endIndex ? nil : quoted
                }
                return straight + curly
            }
            return quoted.filter { words(of: $0) > limit }.map { passage in
                passage.split { $0 == " " || $0 == ">" }.prefix(6).joined(separator: " ")
            }
        }

        public static func comments(of source: Swift.String) -> Swift.String {
            source.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Swift.String in
                let body = line.drop { $0 == " " || $0 == "\t" }
                guard body.hasPrefix("//") || body.hasPrefix("*") || body.hasPrefix("/*") else { return "" }
                return Swift.String(body.drop { $0 == "/" || $0 == "*" }.drop { $0 == " " })
            }
            .joined(separator: "\n")
        }

        static func words(of passage: Swift.Substring) -> Swift.Int {
            passage.split { $0.isWhitespace }.filter { $0.contains { $0.isLetter } }.count
        }
    }
#endif
