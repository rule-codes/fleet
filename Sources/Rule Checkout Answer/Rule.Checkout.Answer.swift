#if Command
    package import Cardinal
    package import Guidance
    import JSON
    package import Rule
    package import Rule_Checkout

    extension Rule.Checkout {
        package struct Answer: Swift.Hashable {
            package let release: Swift.String?
            package let parts: [Guidance::Guidance.Fitting]
            package let past: Cardinal
            package let unjudged: [Unjudged]
        }
    }

    extension Rule.Checkout.Answer {
        package init(_ text: Swift.String) throws(Rule.Error) {
            let document: JSON
            let answer: Guidance::Guidance.Answer
            do throws(JSON.Error) {
                document = try JSON.parse(text)
                answer = try Guidance::Guidance.Answer(json: document)
            } catch {
                throw .configuration("no guidance was received: the answer is not the JSON form of an answer: \(error)")
            }
            self.init(
                release: Swift.String(document["release"] as JSON?),
                parts: answer.parts,
                past: answer.past,
                unjudged: document["unknown"].array?.compactMap(Unjudged.init) ?? []
            )
        }
    }
#endif
