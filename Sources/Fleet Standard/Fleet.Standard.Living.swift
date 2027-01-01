#if Command
    package import Fleet
    internal import WHATWG_DOM
    internal import WHATWG_DOM_Forest
    internal import WHATWG_HTML
    internal import WHATWG_HTML_Tree

    extension Fleet.Standard {
        package struct Living {
            private(set) var headings: [Heading] = []
            private var anchors: Swift.Set<Swift.String> = []

            package init(_ source: Swift.String) {
                let document = WHATWG.HTML.Parser().document(source)
                read(document.node, in: document.tree.forest, as: .text)
                for index in headings.indices where headings[index].anchor == nil {
                    let anchor = free(headings[index].suggested)
                    anchors.insert(anchor)
                    headings[index].anchor = anchor
                }
            }
        }
    }

    extension Fleet.Standard.Living {
        package var contents: Fleet.Standard.Contents {
            var around: [(rank: Swift.Substring, anchor: Swift.String)] = []
            var chapters: [Swift.String] = []
            var sections: [Fleet.Standard.Clause] = []
            var rules: [Fleet.Standard.Clause] = []
            var places: [Fleet.Standard.Clause.ID: Swift.Int] = [:]
            for heading in headings {
                around.removeAll { $0.rank >= heading.rank }
                guard heading.isNumbered, let anchor = heading.anchor else { continue }
                around.append((heading.rank, anchor))
                chapters.append(anchor)
                let path = around.map(\.anchor)
                if heading.isFilled { sections.append(.init(id: .section(anchor), title: heading.words, chapters: [path])) }
                for rule in heading.rules {
                    let id = Fleet.Standard.Clause.ID.rule(rule.name)
                    if let place = places[id] {
                        rules[place] = .init(id: id, title: rules[place].title, chapters: rules[place].chapters + [path])
                    } else {
                        places[id] = rules.endIndex
                        rules.append(.init(id: id, title: rule.title, chapters: [path]))
                    }
                }
            }
            return .init(clauses: sections + rules, chapters: chapters)
        }

        private func free(_ anchor: Swift.String) -> Swift.String {
            guard anchors.contains(anchor) else { return anchor }
            var number = 2
            while anchors.contains("\(anchor)-\(number)") { number += 1 }
            return "\(anchor)-\(number)"
        }

        private mutating func read(_ node: WHATWG.DOM.Node, in forest: WHATWG.DOM.Forest, as part: Part) {
            var part = part
            switch forest[node] {
            case .element(let element):
                guard !["w-nohtml", "w-dev"].contains(where: { Self.value(of: $0, on: element) != nil }) else { return }
                part = open(element, in: part)

            case .text(let text): add(text, to: part)
            default: break
            }
            var child = forest.first(in: node)
            while let next = child {
                read(next, in: forest, as: part)
                child = forest.next(after: next)
            }
        }

        private static func value(of name: Swift.String, on element: WHATWG.DOM.Element) -> Swift.String? {
            element.attributes.first { $0.name.local == name }?.value
        }

        private mutating func open(_ element: WHATWG.DOM.Element, in part: Part) -> Part {
            let anchor = Self.value(of: "id", on: element)
            if let anchor { anchors.insert(anchor) }
            let classes = (Self.value(of: "class", on: element) ?? "").split(whereSeparator: \.isWhitespace)
            if ["h2", "h3", "h4", "h5", "h6"].contains(element.name.local) {
                headings.append(.init(rank: element.name.local.dropFirst(), isNumbered: !classes.contains("no-num"), anchor: anchor))
                return .heading
            }
            return element.name.local == "code" && classes.contains("abnf") ? .grammar : part
        }

        private mutating func add(_ text: Swift.String, to part: Part) {
            guard let last = headings.indices.last else { return }
            switch part {
            case .heading:
                headings[last].title += text
                return

            case .grammar: headings[last].grammar += text
            case .text: break
            }
            if text.contains(where: { !$0.isWhitespace }) { headings[last].isFilled = true }
        }
    }
#endif
