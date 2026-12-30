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

    extension Fleet.Checkout.Answer.Part: Swift.Sendable {}
#endif
