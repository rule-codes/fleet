#if Command
    package import Fleet

    extension Fleet.Standard {
        package struct Text {
            let lines: [Swift.Substring]

            package init(_ text: Swift.String) {
                self.lines = text.split(omittingEmptySubsequences: false) { $0.isNewline }.filter { !Self.isMargin($0) }
            }
        }
    }

    extension Fleet.Standard.Text {
        typealias Heading = (number: Swift.String, title: Swift.String)

        package var clauses: [Fleet.Standard.Clause] {
            var sections: [(heading: Heading, isFilled: Swift.Bool)] = []
            var rules: [Fleet.Standard.Clause] = []
            var seen: Swift.Set<Fleet.Standard.Clause.ID> = []
            var contents: [Heading] = []
            var isContents = false
            var chapter = 0
            for line in lines {
                if line.lowercased().contains(/^\s*table of contents/) { isContents = sections.isEmpty }
                if let heading = Self.heading(line), let next = Self.chapter(of: heading, after: chapter) {
                    isContents = false
                    chapter = next
                    if seen.insert(.section(heading.number)).inserted { sections.append((heading, false)) }
                    continue
                }
                if isContents {
                    if let listed = Self.listed(line) { contents.append(listed) }
                    continue
                }
                if let last = sections.indices.last, line.contains(where: { !$0.isWhitespace }) { sections[last].isFilled = true }
                if let name = Self.rule(line), seen.insert(.rule(name.lowercased())).inserted {
                    rules.append(.init(id: .rule(name), title: line.split(whereSeparator: \.isWhitespace).joined(separator: " ")))
                }
            }
            let counted = sections.filter { $0.isFilled && !Self.isBackMatter($0.heading.title) }.map(\.heading)
            let missed = contents.filter { !Self.isBackMatter($0.title) && seen.insert(.section($0.number)).inserted }
            return (counted + missed).map { .init(id: .section($0.number), title: $0.title) } + rules
        }

        private static func isMargin(_ line: Swift.Substring) -> Swift.Bool {
            line.contains(/\[Page \w+\]\s*$/) || line.contains(/^RFC \d+\s{2,}.*\d{4}\s*$/)
        }

        private static func isBackMatter(_ title: Swift.String) -> Swift.Bool {
            title.lowercased().contains(/references|acknowledg|contributors|authors?'s? address|authors? information|^index$/)
        }

        private static func heading(_ line: Swift.Substring) -> Heading? {
            guard
                let found = line.wholeMatch(
                    of: /(?:Appendix\s+(?<letter>[A-Z])|(?<number>[1-9]\d{0,2}(?:\.\d+)*|[A-Z](?:\.\d+)+|[A-Z](?=\.)))[.:]?\s+(?<title>[\p{L}\d"'`].*?)\s*/
                ),
                !line.contains(/\.\s*\.\s*\.|\s{2,}\d+\s*$/)
            else { return nil }
            return (Swift.String(found.letter ?? found.number ?? ""), Swift.String(found.title))
        }

        private static func chapter(of heading: Heading, after last: Swift.Int) -> Swift.Int? {
            guard let number = Swift.Int(heading.number.prefix { $0 != "." }) else { return last }
            return number > last + 2 ? nil : Swift.max(number, last)
        }

        private static func listed(_ line: Swift.Substring) -> Heading? {
            line.wholeMatch(of: /\s*(?:Appendix\s+)?(?<number>[1-9]\d{0,2}(?:\.\d+)*|[A-Z](?:\.\d+)*)[.:]?\s+(?<title>[\p{L}\d"'`].*?)(?:\s*\.[\s.]*|\s{2,})\d+\s*/)
                .map { (Swift.String($0.number), Swift.String($0.title)) }
        }

        private static func rule(_ line: Swift.Substring) -> Swift.String? {
            guard let found = line.wholeMatch(of: /\s*<?(?<name>[A-Za-z][A-Za-z0-9\-]*)>?\s*=\/?\s+(?<body>\S.*)/) else { return nil }
            let isGrammar =
                found.body.contains(/^(?:["%(\[*<]|\d*\*)/)
                || found.body.contains(/^[A-Za-z][\w\-]*(?:\s*(?:$|[\/;(\["*<%0-9])|\s+[A-Za-z][\w\-]*\s*(?:$|[\/;(\["*%]))/)
            return isGrammar ? Swift.String(found.name) : nil
        }
    }
#endif
