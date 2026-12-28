#if Command
    package import Cardinal
    package import Guidance
    import JSON
    package import Fleet
    package import Fleet_Checkout

    extension Fleet.Checkout {
        package struct Answer: Swift.Hashable {
            package let release: Swift.String?
            package let parts: [Part]
            package let named: [Guidance::Guidance.Fitting]
            package let past: Cardinal
            package let unjudged: [Unjudged]
        }
    }

    extension Fleet.Checkout.Answer {
        package init(_ text: Swift.String) throws(Fleet.Error) {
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
                parts: zip(answer.parts, Self.list(document["parts"])).map { Part($0, stated: $1) },
                named: Self.list(document["named"]).compactMap(Self.judgement),
                past: answer.past,
                unjudged: Self.list(document["unknown"]).compactMap(Unjudged.init)
            )
        }

        private static func list(_ stated: JSON) -> [JSON] { stated.array ?? [] }

        private static func judgement(_ stated: JSON) -> Guidance::Guidance.Fitting? {
            guard let id = Swift.String(stated["id"] as JSON?), let text = Swift.String(stated["text"] as JSON?) else { return nil }
            return .init(id: id, text: text, facts: [])
        }
    }
#endif
