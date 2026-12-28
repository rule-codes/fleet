#if Command && !os(Windows)
    import Guidance
    import Fleet
    import Fleet_Checkout
    import Fleet_Checkout_Answer

    extension Fleet.Checkout.Answer.Part {
        var key: Swift.String { id + " " + fitting.version }

        static func key(judgement id: Swift.String) -> Swift.String { "judgement " + id }

        var judgements: [Swift.String] {
            text.split(separator: "\n").compactMap { line in
                let id = line.dropFirst().prefix { $0 != "]" }
                return line.hasPrefix("[\(id)]:") ? Swift.String(id) : nil
            }
        }

        func showing(_ fitting: Guidance.Fitting) -> Self {
            Self(fitting, guide: guide, isHome: isHome, words: words, names: names)
        }

        static func brought(_ parts: [Self], by texts: [Swift.String], isOwed: (Self) -> Swift.Bool) -> [Self] {
            let asked = parts.filter { part in
                !part.isHome && (isOwed(part) || part.words.contains { word in texts.contains { $0.contains(word) } })
            }
            let brought = Swift.Set(asked.map(\.id) + asked.compactMap(\.guide))
            return parts.filter { $0.isHome || brought.contains($0.id) }
        }
    }
#endif
