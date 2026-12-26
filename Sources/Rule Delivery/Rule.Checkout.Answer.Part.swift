#if Command && !os(Windows)
    import Guidance
    import Rule
    import Rule_Checkout
    import Rule_Checkout_Answer

    extension Rule.Checkout.Answer.Part {
        var key: Swift.String { id + " " + fitting.version }

        static func key(judgement id: Swift.String) -> Swift.String { "judgement " + id }

        var judgements: [Swift.String] {
            text.split(separator: "\n").compactMap { line in
                guard line.first == "[", let end = line.firstIndex(of: "]"), line[line.index(after: end)...].first == ":" else { return nil }
                return Swift.String(line[line.index(after: line.startIndex)..<end])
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
