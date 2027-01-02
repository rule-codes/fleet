#if Command
    internal import Fleet

    extension Fleet.Readme.Fork.Page {
        package static let differs: Swift.String = "## What differs from "

        mutating func state(_ differences: [Swift.String]) {
            guard let index = blocks.firstIndex(where: { $0.hasPrefix(Self.differs) }) else {
                guard !differences.isEmpty else { return }
                blocks.append("\(Self.differs)the original\n\n" + differences.map { "- \($0)" }.joined(separator: "\n"))
                return
            }
            blocks[index] = Self.stating(differences, in: blocks[index])
        }

        private static func stating(_ differences: [Swift.String], in block: Swift.String) -> Swift.String {
            var missing = differences
            var head: [Swift.String] = []
            var rest: [Swift.String] = []
            var hasItem = false
            for (lines, isItem) in pieces(of: block) {
                if isItem {
                    head += rest
                    rest = []
                    hasItem = true
                    if let index = missing.firstIndex(of: text(of: lines)) {
                        missing.remove(at: index)
                        head += lines.map(Swift.String.init)
                    }
                } else if let line = lines.first, !line.allSatisfy(\.isWhitespace) || (rest.last ?? head.last)?.allSatisfy(\.isWhitespace) != true {
                    rest.append(Swift.String(line))
                }
            }
            let added = missing.map { "- \($0)" }
            let isJoined = added.isEmpty || rest.first?.allSatisfy(\.isWhitespace) != false
            let kept = hasItem ? head + added + (isJoined ? [] : [""]) + rest : added.isEmpty ? rest : rest + [""] + added
            return kept.trimmingSuffix { $0.allSatisfy(\.isWhitespace) }.joined(separator: "\n")
        }

        static func pieces(of block: Swift.String) -> [(lines: [Swift.Substring], isItem: Swift.Bool)] {
            var pieces: [(lines: [Swift.Substring], isItem: Swift.Bool)] = []
            var fence = Fleet.Readme.Fence()
            var isOpen = false
            for line in block.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
                let isCode = fence.holds(line)
                if !isCode, line.hasPrefix("- ") || line.hasPrefix("* ") {
                    pieces.append(([line], true))
                    isOpen = true
                } else if isOpen, !isCode, !line.allSatisfy(\.isWhitespace), !line.hasPrefix("#"), var item = pieces.popLast() {
                    item.lines.append(line)
                    pieces.append(item)
                } else {
                    pieces.append(([line], false))
                    isOpen = false
                }
            }
            return pieces
        }

        static func text(of item: [Swift.Substring]) -> Swift.String {
            item.enumerated().map { index, line in Swift.String((index == 0 ? line.dropFirst(2) : line).drop(while: \.isWhitespace)) }.joined(separator: " ")
        }
    }
#endif
