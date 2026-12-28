#if Command && !os(Windows)
    import Guidance
    import Fleet
    import Fleet_Checkout
    import Fleet_Checkout_Answer

    extension Fleet.Delivery.Hook {
        struct Held {
            let part: Fleet.Checkout.Answer.Part
            let named: [Guidance.Fitting]
        }
    }

    extension Fleet.Delivery.Hook.Held {
        var texts: [Swift.String] { [part.text] + named.map(\.text) }

        static func all(_ parts: [Fleet.Checkout.Answer.Part], named: [Guidance.Fitting], isShown: (Swift.String) -> Swift.Bool) -> [Self] {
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
