#if Command
    internal import Fleet

    extension Fleet.Readme.Fork.Page {
        package static let differs: Swift.String = "## What differs from "

        mutating func state(_ differences: [Swift.String]) {
            guard let index = blocks.firstIndex(where: { $0.hasPrefix(Self.differs) }) else {
                blocks.append("\(Self.differs)the original\n\n" + differences.map { "- \($0)" }.joined(separator: "\n"))
                return
            }
            blocks[index] = Self.stating(differences, in: blocks[index])
        }

        private static func stating(_ differences: [Swift.String], in block: Swift.String) -> Swift.String {
            var missing = differences
            var pieces: [(lines: [Swift.Substring], isItem: Swift.Bool)] = []
            var fence = Fleet.Readme.Fence()
            var isOpen = false
            for line in block.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
                let isCode = fence.holds(line)
                if !isCode, line.hasPrefix("- ") || line.hasPrefix("* ") {
                    pieces.append(([line], true))
                    isOpen = true
                } else if isOpen, !isCode, !line.allSatisfy(\.isWhitespace), !line.hasPrefix("#") {
                    pieces[pieces.count - 1].lines.append(line)
                } else {
                    pieces.append(([line], false))
                    isOpen = false
                }
            }
            var kept: [Swift.String] = []
            var end: Swift.Int?
            for (lines, isItem) in pieces {
                if isItem {
                    if let index = missing.firstIndex(of: text(of: lines)) {
                        missing.remove(at: index)
                        kept += lines.map(Swift.String.init)
                    }
                    end = kept.count
                } else if let line = lines.first, !line.allSatisfy(\.isWhitespace) || kept.last?.allSatisfy(\.isWhitespace) != true {
                    kept.append(Swift.String(line))
                }
            }
            let added = missing.map { "- \($0)" }
            if let end {
                kept.insert(contentsOf: added, at: end)
            } else {
                kept += added.isEmpty ? [] : [""] + added
            }
            return kept.trimmingSuffix { $0.allSatisfy(\.isWhitespace) }.joined(separator: "\n")
        }

        private static func text(of item: [Swift.Substring]) -> Swift.String {
            ([item[0].dropFirst(2)] + item.dropFirst()).map { Swift.String($0.drop(while: \.isWhitespace)) }.joined(separator: " ")
        }
    }
#endif
