#if Command
    import JSON
    public import Fleet
    public import Fleet_Checkout

    extension Fleet.Checkout.Answer {
        public struct Unjudged: Swift.Hashable {
            public let id: Swift.String
            public let classes: [Swift.String]

            public init(id: Swift.String, classes: [Swift.String] = []) {
                self.id = id
                self.classes = classes
            }
        }
    }

    extension Fleet.Checkout.Answer.Unjudged {
        init?(_ stated: JSON) {
            if let id = Swift.String(stated as JSON?) {
                self.init(id: id)
            } else if let id = Swift.String(stated["id"] as JSON?) {
                self.init(id: id, classes: stated["classes"].array?.compactMap { Swift.String($0 as JSON?) } ?? [])
            } else {
                return nil
            }
        }
    }

    extension Fleet.Checkout.Answer.Unjudged: Swift.Sendable {}
#endif
