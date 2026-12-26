#if Command && !os(Windows)
    import Guidance
    import Rule
    import Rule_Checkout
    import Rule_Checkout_Answer

    extension Rule.Delivery.Hook {
        struct Held {
            let part: Rule.Checkout.Answer.Part
            let named: [Guidance.Fitting]
        }
    }

    extension Rule.Delivery.Hook.Held {
        var size: Swift.Int { named.reduce(part.text.count) { $0 + $1.text.count } }

        static func all(_ parts: [Rule.Checkout.Answer.Part], named: [Guidance.Fitting], isShown: (Swift.String) -> Swift.Bool) -> [Self] {
            var had = Swift.Set(parts.flatMap(\.judgements))
            return parts.map { part in
                Self(
                    part: part,
                    named: part.names.compactMap { id in
                        guard let judgement = named.first(where: { $0.id == id }), !isShown(id), had.insert(id).inserted else { return nil }
                        return judgement
                    }
                )
            }
        }
    }
#endif
