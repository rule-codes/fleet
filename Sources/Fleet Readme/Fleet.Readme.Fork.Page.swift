#if Command
    internal import Fleet

    extension Fleet.Readme.Fork {
        package struct Page: Sendable, Hashable {
            var blocks: [Swift.String] = []
            var original: Swift.String?
            var foreign: [Swift.String] = []
        }
    }

    extension Fleet.Readme.Fork.Page {
        package static let original: Swift.String = "## The original's README"

        package static let swap: Swift.String = "## Use it in place of the original"

        package static let licence: Swift.String = "## License"

        private static func parted(_ text: Swift.String) -> (head: Swift.String, original: Swift.String?) {
            let whole = "\n\(text)"
            guard let heading = whole.firstRange(of: "\n\(original)\n") else { return (text, nil) }
            let rest = whole[heading.upperBound...]
            return (Swift.String(whole[..<heading.lowerBound].dropFirst()), Swift.String(rest.hasPrefix("\n") ? rest.dropFirst() : rest))
        }

        init(finished text: Swift.String, of fork: Fleet.Readme.Fork) {
            let (head, original) = Self.parted(text)
            self.original = original
            var sections: [(title: Swift.String?, lines: [Swift.Substring])] = [(nil, [])]
            var fence = Fleet.Readme.Fence()
            for line in head.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
                if !fence.holds(line), line.hasPrefix("## ") {
                    sections.append((Swift.String(line.trimmingSuffix(while: \.isWhitespace)), [line]))
                } else {
                    sections[sections.endIndex - 1].lines.append(line)
                }
            }
            for (title, lines) in sections {
                switch title {
                case nil:
                    add(Self.introduction(lines, of: fork))

                case Self.swap:
                    foreign += lines.dropFirst().filter { !Fleet.Readme.Fork.isSwap($0) }.map(Swift.String.init)

                case Self.licence, "## Licence":
                    let rest = Self.block(Self.attribution(lines.dropFirst()))
                    if !rest.isEmpty { keep(rest) }

                default:
                    add(lines)
                }
            }
        }

        init(unfinished text: Swift.String, of fork: Fleet.Readme.Fork) {
            let (head, original) = Self.parted(text)
            let lines = head.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            let first = lines.first { !$0.allSatisfy(\.isWhitespace) }
            guard let original, first == "# \(fork.repository.name)" else {
                if !text.isEmpty { self.original = text }
                return
            }
            self.original = original
            foreign = Self.introduction(lines, of: fork).filter { !$0.allSatisfy(\.isWhitespace) }.map(Swift.String.init)
        }

        private mutating func add(_ lines: [Swift.Substring]) {
            let block = Self.block(lines)
            if !block.isEmpty { blocks.append(block) }
        }

        private mutating func keep(_ attribution: Swift.String) {
            let title = Fleet.Readme.Kept.notice.rawValue
            if let index = blocks.firstIndex(where: { $0 == title || $0.hasPrefix("\(title)\n") }) {
                blocks[index] += "\n\n\(attribution)"
            } else {
                blocks.append("\(title)\n\n\(attribution)")
            }
        }

        private static func block(_ lines: [Swift.Substring]) -> Swift.String {
            var kept = lines.drop { $0.allSatisfy(\.isWhitespace) }
            while kept.last?.allSatisfy(\.isWhitespace) == true { kept.removeLast() }
            return kept.joined(separator: "\n")
        }

        private static func introduction(_ lines: [Swift.Substring], of fork: Fleet.Readme.Fork) -> [Swift.Substring] {
            var rest = lines.drop { $0.allSatisfy(\.isWhitespace) }
            if rest.first?.hasPrefix("# ") == true { rest = rest.dropFirst().drop { $0.allSatisfy(\.isWhitespace) } }
            while let line = rest.first, fork.isOpening(line) {
                rest = rest.dropFirst().drop { $0.allSatisfy(\.isWhitespace) }
            }
            return Swift.Array(rest)
        }

        private static func attribution(_ lines: Swift.ArraySlice<Swift.Substring>) -> [Swift.Substring] {
            var rest = lines.filter { !Fleet.Readme.Fork.isLicence($0) }.drop { $0.allSatisfy(\.isWhitespace) }
            guard var line = rest.first else { return [] }
            for said in [
                "This package's own code is under AGPL 3.0 only, in `LICENSE`.", "rule.codes sells a commercial licence for it at https://rule.codes.",
            ] where line.hasPrefix(said) {
                line = line.dropFirst(said.count).drop { $0 == " " }
            }
            rest[rest.startIndex] = line
            return Swift.Array(rest)
        }
    }
#endif
