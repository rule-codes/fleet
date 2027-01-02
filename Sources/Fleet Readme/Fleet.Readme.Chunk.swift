#if Command
    package import Fleet

    extension Fleet.Readme {
        private struct Chunk {
            let heading: Swift.String
            var lines: [Swift.Substring]

            var text: Swift.String {
                lines.trimmingSuffix { $0.allSatisfy(\.isWhitespace) }.joined(separator: "\n")
            }
        }

        private static func chunks(of text: Swift.String) -> [Chunk] {
            var chunks: [Chunk] = []
            var open = Chunk(heading: "", lines: [])
            var fence = Fence()
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                if !fence.holds(line), line.hasPrefix("## ") {
                    chunks.append(open)
                    open = Chunk(heading: Swift.String(line.trimmingSuffix { $0 == " " }), lines: [line])
                } else {
                    open.lines.append(line)
                }
            }
            return chunks + [open]
        }

        private static func generated(_ text: Swift.String?) -> [Swift.String]? {
            text.map { chunks(of: $0).filter { $0.heading != start }.map(\.text) }
        }

        private static func isLicence(_ chunk: Chunk) -> Swift.Bool {
            chunk.heading == Fork.Page.licence || chunk.heading == "## Licence"
        }

        private static func differs(_ chunk: Chunk) -> Swift.Bool {
            chunk.heading.hasPrefix(Fork.Page.differs)
        }

        private static func items(of chunks: [Chunk]) -> [[Swift.Substring]] {
            chunks.filter(differs).flatMap { Fork.Page.pieces(of: $0.lines.joined(separator: "\n")).filter(\.isItem).map(\.lines) }
        }

        private static func written(_ text: Swift.String?, of original: Fleet.Repository.Slug) -> [[Swift.String]]? {
            text.map { text in
                let all = chunks(of: Fork.Page.parted(text).head)
                let opening = Fork.Page.parted(all.first?.lines ?? [], of: original).generated
                return [opening.map(Swift.String.init), all.filter(isLicence).map(\.text), items(of: all).map { Fork.Page.text(of: $0) }]
            }
        }

        private static func restating(_ items: [[Swift.Substring]], in chunks: [Chunk]) -> [Chunk] {
            var left = items[...]
            var last: (chunk: Swift.Int, line: Swift.Int)?
            var chunks = chunks
            for index in chunks.indices where differs(chunks[index]) {
                var lines: [Swift.Substring] = []
                for piece in Fork.Page.pieces(of: chunks[index].lines.joined(separator: "\n")) {
                    guard piece.isItem else {
                        lines += piece.lines
                        continue
                    }
                    lines += left.popFirst() ?? []
                    last = (index, lines.count)
                }
                chunks[index].lines = lines
            }
            guard !left.isEmpty else { return chunks }
            let added = left.flatMap { $0 }
            if let last {
                chunks[last.chunk].lines.insert(contentsOf: added, at: last.line)
            } else if let index = chunks.firstIndex(where: differs) {
                chunks[index].lines = chunks[index].text.split(separator: "\n", omittingEmptySubsequences: false) + [""] + added
            }
            return chunks
        }

        private static func restored(_ text: Swift.String, from source: Swift.String, of original: Fleet.Repository.Slug) -> Swift.String {
            let (head, kept) = Fork.Page.parted(text)
            let held = chunks(of: Fork.Page.parted(source).head)
            var restored = chunks(of: head)
            let opening = Fork.Page.parted(held.first?.lines ?? [], of: original).generated
            let rest = Fork.Page.parted(restored.first?.lines ?? [], of: original).rest
            restored[0].lines = Swift.Array((opening.flatMap { [$0, ""] } + rest).trimmingSuffix { $0.allSatisfy(\.isWhitespace) })
            let stated = items(of: held)
            if restored.contains(where: differs) {
                restored = restating(stated, in: restored)
            } else if !stated.isEmpty {
                restored.insert(contentsOf: held.filter(differs), at: restored.firstIndex(where: isLicence) ?? restored.endIndex)
            }
            let end = restored.firstIndex(where: isLicence) ?? restored.endIndex
            restored.removeAll(where: isLicence)
            restored.insert(contentsOf: held.filter(isLicence), at: Swift.min(end, restored.endIndex))
            let joined = restored.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n\n")
            guard let kept else { return joined + "\n" }
            return "\(joined)\n\n\(Fork.Page.original)\n\n\(kept)"
        }

        package static func rewritten(_ text: Swift.String?, from source: Swift.String?, upstream: Fleet.Repository.Slug?) -> Swift.Bool {
            guard let upstream else { return generated(text) != generated(source) }
            return written(text, of: upstream) != written(source, of: upstream)
        }

        package static func restored(_ text: Swift.String?, from source: Swift.String?, upstream: Fleet.Repository.Slug?) -> Swift.String? {
            guard let source else { return nil }
            guard let text else { return source }
            if let upstream { return restored(text, from: source, of: upstream) }
            let held = chunks(of: source)
            var left = chunks(of: text).filter { $0.heading == start }
            guard left.map(\.text) != held.filter({ $0.heading == start }).map(\.text) else { return source }
            var restored: [Chunk] = []
            for chunk in held {
                guard chunk.heading == start else {
                    restored.append(chunk)
                    continue
                }
                guard let index = left.firstIndex(where: { $0.heading == chunk.heading }) else { continue }
                restored.append(left.remove(at: index))
            }
            let end = restored.firstIndex { $0.heading == Section.leftOut.rawValue || $0.heading == Section.notice.rawValue }
            restored.insert(contentsOf: left, at: end ?? restored.endIndex)
            return restored.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n\n") + "\n"
        }
    }
#endif
