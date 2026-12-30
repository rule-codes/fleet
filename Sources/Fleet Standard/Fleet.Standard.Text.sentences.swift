#if Command
    internal import Byte
    internal import NIST_FIPS_180
    package import Fleet

    extension Fleet.Standard.Text {
        package var sentences: [Fleet.Standard.Clause] {
            var seen: Swift.Set<Fleet.Standard.Clause.ID> = []
            var sentences: [Fleet.Standard.Clause] = []
            for (section, body) in read().bodies {
                for sentence in body.paragraphs.flatMap(Self.sentences) where Self.binds(sentence) {
                    let text = sentence.joined(separator: " ")
                    let digest = NIST.FIPS.`180`.SHA256.digest(text.utf8.map(Byte.init(_:))).hex
                    let id = Fleet.Standard.Clause.ID.sentence("\(section)-\(digest.prefix(8))")
                    if seen.insert(id).inserted { sentences.append(.init(id: id, title: text)) }
                }
            }
            return sentences
        }

        private static func sentences(of paragraph: [Swift.Substring]) -> [[Swift.String]] {
            var words: [Swift.String] = []
            var isBroken = false
            for line in paragraph {
                var parts = line.split(whereSeparator: \.isWhitespace).map(Swift.String.init)
                if isBroken, let first = parts.first, let head = words.popLast() { parts = [head + first] + parts.dropFirst() }
                words += parts
                isBroken = parts.last.map { $0.count > 1 && $0.hasSuffix("-") && !$0.hasSuffix("--") } ?? false
            }
            var sentences: [[Swift.String]] = []
            var sentence: [Swift.String] = []
            for (word, next) in zip(words, words.dropFirst().map(Swift.Optional.some) + [nil]) {
                sentence.append(word)
                if ends(word, before: next) {
                    sentences.append(sentence)
                    sentence = []
                }
            }
            return sentence.isEmpty ? sentences : sentences + [sentence]
        }

        private static func ends(_ word: Swift.String, before next: Swift.String?) -> Swift.Bool {
            guard let opening = next?.first, opening.isUppercase || "\"([".contains(opening) else { return false }
            guard let end = word.last(where: { !")\"'".contains($0) }), ".?!".contains(end) else { return false }
            return !["e.g.", "i.e.", "cf.", "vs."].contains(Swift.String(word.lowercased().drop { "([\"".contains($0) }))
        }

        private static func binds(_ sentence: [Swift.String]) -> Swift.Bool {
            sentence.contains { word in
                !word.hasPrefix("\"") && ["MUST", "SHOULD", "REQUIRED"].contains(word.filter(\.isLetter))
            }
        }
    }
#endif
