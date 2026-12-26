#if Command && !os(Windows)
    import Guidance
    internal import Rule

    extension Rule.Delivery.Hook {
        static let missing =
            "No judgement text of rule.codes came before this write: the host did not answer and this machine holds no copy. "
            + "The write went through. `rule codes context` asks again."

        package static func unreached(_ names: [Swift.String]) -> Swift.String {
            let which = names.isEmpty ? "before this write" : "for \(names.joined(separator: "; "))"
            return "No text came \(which): the host did not answer in time. `rule codes context` prints it."
        }

        static func message(_ parts: [Guidance.Fitting], age: Swift.Duration?) -> Swift.String {
            let isOne = parts.count == 1
            var lines = [
                "Nothing is forbidden and nothing went wrong. rule.codes has \(isOne ? "a text that fits" : "\(parts.count) texts that fit") "
                    + "what you are about to write, and this call was held once so that you read \(isOne ? "it" : "them") first; "
                    + "nothing of the call has run, but calls sent beside it did, without its change. Read, then adjust the call where the "
                    + "\(isOne ? "text asks" : "texts ask") for it, or send the same call again if it already follows \(isOne ? "it" : "them"). "
                    + "The same text does not hold you again. This is routine and needs no report."
            ]
            if let age { lines.append("The host did not answer: this is the copy of \(age.components.seconds / 3_600) hours ago.") }
            let judgements = parts.filter { $0.text.hasPrefix("[\($0.id)]: ") }
            for part in parts where !judgements.contains(part) {
                lines += ["", "# \(part.id), version \(part.version)", ""]
                if !part.facts.isEmpty { lines += ["Fits because: \(part.facts.joined(separator: ", ")).", ""] }
                lines += [Self.trimmed(part.text), "", "[end of \(part.id), version \(part.version)]"]
            }
            if !judgements.isEmpty {
                lines += ["", "# Judgements that fit, which no lint checks", ""] + judgements.map { "- " + Self.trimmed($0.text) }
            }
            return lines.joined(separator: "\n")
        }

        private static func trimmed(_ text: Swift.String) -> Swift.String {
            var rest = text[...]
            while rest.first?.isNewline == true { rest = rest.dropFirst() }
            while rest.last?.isNewline == true { rest = rest.dropLast() }
            return Swift.String(rest)
        }
    }
#endif
