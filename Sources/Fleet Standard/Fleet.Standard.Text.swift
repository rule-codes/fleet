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
            var bodies: [Swift.String: Body] = [:]
            var sections: [Heading] = []
            var filled: Swift.Set<Swift.String> = []
            var rules: [Fleet.Standard.Clause] = []
            var seen: Swift.Set<Fleet.Standard.Clause.ID> = []
            var contents: [Heading] = []
            var isContents = false
            var chapter = Cardinal.zero
            for line in lines {
                if Self.isMargin(line) {
                    if let last = sections.last { bodies[last.number, default: .init()].interrupt() }
                    continue
                }
                if line.lowercased().contains(/^\s*table of contents/) { isContents = sections.isEmpty }
                if let heading = Self.heading(line), let next = Self.chapter(of: heading, after: chapter) {
                    isContents = false
                    chapter = next
                    if seen.insert(.section(heading.number)).inserted { sections.append(heading) }
                    continue
                }
                if isContents {
                    if let listed = Self.listed(line) { contents.append(listed) }
                    continue
                }
                if let last = sections.last {
                    if line.contains(where: { !$0.isWhitespace }) { filled.insert(last.number) }
                    bodies[last.number, default: .init()].add(line)
                }
                if let name = Self.rule(line), seen.insert(.rule(name.lowercased())).inserted {
                    rules.append(.init(id: .rule(name), title: line.split(whereSeparator: \.isWhitespace).joined(separator: " ")))
                }
            }
            let counted = sections.filter { filled.contains($0.number) && !Self.isBackMatter($0.title) }
            let missed = contents.filter { !Self.isBackMatter($0.title) && seen.insert(.section($0.number)).inserted }
            return (
                (counted + missed).map { .init(id: .section($0.number), title: $0.title) } + rules,
                counted.compactMap { heading in bodies[heading.number].map { (heading.number, $0) } }
            )
        }

        static func match<Output>(_ text: Swift.Substring, _ pattern: Regex<Output>) -> Output? {
            text.wholeMatch(of: pattern)?.output
        }

        private static func isMargin(_ line: Swift.Substring) -> Swift.Bool {
            line.contains(/\[Page \w+\]\s*$/) || line.contains(/^RFC \d+\s{2,}.*\d{4}\s*$/)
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

        private static func rule(_ line: Swift.Substring) -> Swift.String? {
            guard let found = match(line, /\s*<?(?<name>[A-Za-z][A-Za-z0-9\-]*)>?\s*=\/?\s+(?<body>\S.*)/) else { return nil }
            let isStatement = found.body.contains(/;\s*$/)
            let isGrammar =
                found.body.contains(/^(?:["%(\[*<]|\d*\*|\d+[(<])/)
                || found.body.contains(/^(?:[1-9]\d*)?[A-Za-z][\w\-]*(?:\s*(?:$|[\/;(\["*<%0-9])|\s+[A-Za-z][\w\-]*\s*(?:$|[\/;(\["*%]))/)
            return isGrammar && !isStatement ? Swift.String(found.name) : nil
        }
    }
#endif
