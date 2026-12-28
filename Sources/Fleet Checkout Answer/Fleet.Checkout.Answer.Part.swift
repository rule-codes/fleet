#if Command
    package import Guidance
    import JSON
    internal import Fleet
    internal import Fleet_Checkout

    extension Fleet.Checkout.Answer {
        package struct Part: Swift.Hashable {
            package let fitting: Guidance::Guidance.Fitting
            package let guide: Swift.String?
            package let isHome: Swift.Bool
            package let words: [Swift.String]
            package let names: [Swift.String]

            package init(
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
        package var id: Swift.String { fitting.id }
        package var text: Swift.String { fitting.text }
        package var facts: [Swift.String] { fitting.facts }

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
#endif
