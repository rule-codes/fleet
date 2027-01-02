#if Command
    internal import Fleet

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

        private static func persons(_ heading: Swift.String, fork: Swift.Bool) -> Swift.Bool {
            guard fork else { return heading == Kept.start.rawValue }
            return !(heading.isEmpty || heading == Fork.Page.licence || heading == "## Licence" || heading.hasPrefix(Fork.Page.differs))
        }

        private static func generated(_ text: Swift.String?, fork: Swift.Bool) -> [Swift.String]? {
            text.map { chunks(of: $0).filter { !persons($0.heading, fork: fork) }.map(\.text) }
        }

        package static func rewritten(_ text: Swift.String?, from source: Swift.String?, fork: Swift.Bool) -> Swift.Bool {
            generated(text, fork: fork) != generated(source, fork: fork)
        }

        package static func restored(_ text: Swift.String?, from source: Swift.String?, fork: Swift.Bool) -> Swift.String? {
            guard let source else { return nil }
            guard let text else { return source }
            let held = chunks(of: source)
            var left = chunks(of: text).filter { persons($0.heading, fork: fork) }
            guard left.map(\.text) != held.filter({ persons($0.heading, fork: fork) }).map(\.text) else { return source }
            var restored: [Chunk] = []
            for chunk in held {
                guard persons(chunk.heading, fork: fork) else {
                    restored.append(chunk)
                    continue
                }
                guard let index = left.firstIndex(where: { $0.heading == chunk.heading }) else { continue }
                restored.append(left.remove(at: index))
            }
            let end = restored.firstIndex { $0.heading == Kept.leftOut.rawValue || $0.heading == Kept.notice.rawValue }
            restored.insert(contentsOf: left, at: end ?? restored.endIndex)
            return restored.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n\n") + "\n"
        }
    }
#endif
