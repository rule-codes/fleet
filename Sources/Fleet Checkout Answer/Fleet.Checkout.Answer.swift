#if Command
    public import Cardinal
    public import Guidance
    import JSON
    public import Fleet
    public import Fleet_Checkout

    extension Fleet.Checkout {
        public struct Answer: Swift.Hashable {
            public let release: Swift.String?
            public let parts: [Part]
            public let named: [Guidance::Guidance.Fitting]
            public let past: Cardinal
            public let unjudged: [Unjudged]
        }
    }

    extension Fleet.Checkout.Answer {
        public init(_ text: Swift.String) throws(Fleet.Error) {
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

    extension Fleet.Checkout.Answer: Swift.Sendable {}
#endif
