#if Command
    public import Guidance
    import JSON
    public import Fleet
    public import Fleet_Checkout

    extension Fleet.Checkout.Answer {
        public struct Part: Swift.Hashable {
            public let fitting: Guidance::Guidance.Fitting
            public let guide: Swift.String?
            public let isHome: Swift.Bool
            public let words: [Swift.String]
            public let names: [Swift.String]

            public init(
                _ fitting: Guidance::Guidance.Fitting,
                guide: Swift.String? = nil,
                isHome: Swift.Bool = true,
                words: [Swift.String] = [],
                names: [Swift.String] = []
            ) {
                self.fitting = fitting
                self.guide = guide
                self.isHome = isHome
                self.words = words
                self.names = names
            }
        }
    }

    extension Fleet.Checkout.Answer.Part {
        public var id: Swift.String { fitting.id }
        public var text: Swift.String { fitting.text }
        public var facts: [Swift.String] { fitting.facts }

        init(_ fitting: Guidance::Guidance.Fitting, stated: JSON) {
            self.init(
                fitting,
                guide: Swift.String(stated["guide"] as JSON?),
                isHome: Swift.Bool(stated["home"]) ?? true,
                words: Self.texts(stated["words"]),
                names: Self.texts(stated["names"])
            )
        }

        private static func texts(_ stated: JSON) -> [Swift.String] {
            stated.array?.compactMap { Swift.String($0 as JSON?) } ?? []
        }
    }

    extension Fleet.Checkout.Answer.Part {
        public var judgements: [Swift.String] {
            text.split(separator: "\n").compactMap { line in
                let id = line.dropFirst().prefix { $0 != "]" }
                return line.hasPrefix("[\(id)]:") ? Swift.String(id) : nil
            }
        }

        public static func brought(
            _ parts: [Self],
            by texts: [Swift.String],
            isOwed: (Self) -> Swift.Bool = { _ in false }
        ) -> [Self] {
            let written = texts.joined(separator: "\u{0}")
            let asked = parts.filter { part in
                !part.isHome && (isOwed(part) || part.words.contains { written.contains($0) })
            }
            let brought = Swift.Set(asked.map(\.id) + asked.compactMap(\.guide))
            return parts.filter { $0.isHome || brought.contains($0.id) }
        }

        public static func additions(
            to parts: [Self],
            from named: [Guidance::Guidance.Fitting],
            isShown: (Swift.String) -> Swift.Bool = { _ in false }
        ) -> [[Guidance::Guidance.Fitting]] {
            var had = Swift.Set(parts.flatMap(\.judgements))
            let known = Swift.Dictionary(named.map { ($0.id, $0) }) { first, _ in first }
            return parts.map { part in
                part.names.compactMap { id in
                    guard let judgement = known[id], !isShown(id), had.insert(id).inserted else { return nil }
                    return judgement
                }
            }
        }
    }

    extension Fleet.Checkout.Answer.Part: Swift.Sendable {}
#endif
