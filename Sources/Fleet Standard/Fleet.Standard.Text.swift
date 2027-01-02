#if Command
    internal import Cardinal
    package import Fleet

    extension Fleet.Standard {
        package struct Text {
            let lines: [Swift.Substring]

            package init(_ text: Swift.String) {
                self.lines = text.split(omittingEmptySubsequences: false) { $0.isNewline }
            }
        }
    }

    extension Fleet.Standard.Text {
        typealias Heading = (number: Swift.String, title: Swift.String)

        package var clauses: [Fleet.Standard.Clause] { read().clauses }

        func read() -> (clauses: [Fleet.Standard.Clause], bodies: [(section: Swift.String, body: Body)]) {
            let numbered = sections(under: numbered)
            let read = numbered.clauses.isEmpty ? sections(under: underlined) : numbered
            let rules = Rule.rules(in: lines.filter { !Self.isMargin($0) })
            return (read.clauses + rules.map { .init(id: .rule($0.name), title: $0.title) }, read.bodies)
        }

        private func sections(under headings: [Swift.Int: Heading]) -> (clauses: [Fleet.Standard.Clause], bodies: [(section: Swift.String, body: Body)]) {
            var bodies: [Swift.String: Body] = [:]
            var sections: [Heading] = []
            var filled: Swift.Set<Swift.String> = []
            var seen: Swift.Set<Swift.String> = []
            var contents: [Heading] = []
            var isContents = false
            for (index, line) in lines.enumerated() {
                if Self.isMargin(line) {
                    if let last = sections.last { bodies[last.number, default: .init()].interrupt() }
                    continue
                }
                if line.lowercased().contains(/^\s*table of contents/) { isContents = sections.isEmpty }
                if let heading = headings[index] {
                    isContents = false
                    if seen.insert(heading.number).inserted { sections.append(heading) }
                    continue
                }
                if isContents {
                    if let listed = Self.listed(line) { contents.append(listed) }
                    continue
                }
                if let last = sections.last, !Self.isUnderline(line) {
                    if line.contains(where: { !$0.isWhitespace }) { filled.insert(last.number) }
                    bodies[last.number, default: .init()].add(line)
                }
            }
            let counted = sections.filter { filled.contains($0.number) && !Self.isBackMatter($0.title) }
            let missed = contents.filter { !Self.isBackMatter($0.title) && seen.insert($0.number).inserted }
            return (
                (counted + missed).map { .init(id: .section($0.number), title: $0.title) },
                counted.compactMap { heading in bodies[heading.number].map { (heading.number, $0) } }
            )
        }

        private var numbered: [Swift.Int: Heading] {
            var headings: [Swift.Int: Heading] = [:]
            var chapter = Cardinal.zero
            for (index, line) in lines.enumerated() where !Self.isMargin(line) {
                guard let heading = Self.heading(line), let next = Self.chapter(of: heading, after: chapter) else { continue }
                chapter = next
                headings[index] = heading
            }
            return headings
        }

        private var underlined: [Swift.Int: Heading] {
            var headings: [Swift.Int: Heading] = [:]
            for (index, (line, next)) in zip(lines, lines.dropFirst()).enumerated() where line.first?.isLetter == true && Self.isUnderline(next) {
                let words = line.split(whereSeparator: \.isWhitespace)
                let anchor = words.map { $0.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "-" } }.filter { !$0.isEmpty }
                headings[index] = (anchor.joined(separator: "-"), words.joined(separator: " "))
            }
            return headings
        }

        static func match<Output>(_ text: Swift.Substring, _ pattern: Regex<Output>) -> Output? {
            text.wholeMatch(of: pattern)?.output
        }

        private static func isMargin(_ line: Swift.Substring) -> Swift.Bool {
            line.contains(/\[[Pp]age \w+\]\s*$|^\[page \w+\]\s/) || line.contains(/^RFC \d+\s{2,}.*\d{4}\s*$/)
        }

        private static func isUnderline(_ line: Swift.Substring) -> Swift.Bool {
            line.contains(/^(?:-{3,}|={3,})\s*$/)
        }

        private static func isBackMatter(_ title: Swift.String) -> Swift.Bool {
            title.lowercased().contains(/^(?:normative |informative |informational )?references$|acknowledg|contributors|authors?'s? address|authors? information|^index$/)
        }

        private static func heading(_ line: Swift.Substring) -> Heading? {
            guard
                let found = match(
                    line,
                    /(?:Appendix\s+(?<letter>[A-Z])|(?<number>[1-9]\d{0,2}(?:\.\d+)*|[A-Z](?:\.\d+)+|[A-Z](?=\.)))[.:]?\s+(?<title>[\p{L}\d"'`].*?)\s*/
                ),
                !line.contains(/\.\s*\.\s*\.|\s{2,}\d+\s*$/)
            else { return nil }
            return ([found.letter, found.number].compactMap { $0 }.joined(), Swift.String(found.title))
        }

        private static func chapter(of heading: Heading, after last: Cardinal) -> Cardinal? {
            guard let number = Swift.UInt(heading.number.prefix { $0 != "." }).map({ Cardinal($0) }) else { return last }
            return number > last.add.saturating(Cardinal(2)) ? nil : Swift.max(number, last)
        }

        private static func listed(_ line: Swift.Substring) -> Heading? {
            match(line, /\s*(?:Appendix\s+)?(?<number>[1-9]\d{0,2}(?:\.\d+)*|[A-Z](?:\.\d+)*)[.:]?\s+(?<title>[\p{L}\d"'`].*?)(?:\s*\.[\s.]*|\s{2,})\d+\s*/)
                .map { (Swift.String($0.number), Swift.String($0.title)) }
        }
    }
#endif
