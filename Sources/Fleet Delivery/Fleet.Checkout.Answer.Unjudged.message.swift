#if Command && !os(Windows)
    import Fleet
    import Fleet_Checkout
    import Fleet_Checkout_Answer

    extension Fleet.Checkout.Answer.Unjudged {
        static func message(_ parts: [Self], repository: Fleet.Repository.Slug) -> Swift.String? {
            guard !parts.isEmpty else { return nil }
            let names = parts.filter { part in !parts.contains { part.belongs(to: $0) } }.map { part in
                let under = parts.filter { $0.belongs(to: part) }.map { $0.id.dropFirst(part.id.count) }
                return part.id + (under.isEmpty ? "" : " with " + under.joined(separator: " and ")) + part.fits
            }
            return "Not judged, because census states no class for \(repository) publicly: \(names.joined(separator: ", ")). "
                + "If this repository is one of those, ask the signed-in rule.codes tool guidance with the same facts."
        }

        private func belongs(to other: Self) -> Swift.Bool {
            other.classes == classes && !other.id.contains("/") && id.hasPrefix(other.id + "/")
        }

        private var fits: Swift.String {
            let names = classes.map { name in
                var words = ""
                for character in name {
                    if character == "-" {
                        words += " "
                    } else if character.isUppercase {
                        words += " " + character.lowercased()
                    } else {
                        words.append(character)
                    }
                }
                return (words.first.map("aeiou".contains) == true ? "an " : "a ") + words
            }
            return names.isEmpty ? "" : " (fits \(names.joined(separator: " or ")))"
        }
    }
#endif
