#if Command
    import JSON
    internal import Fleet
    internal import Fleet_Checkout

    extension Fleet.Checkout.Answer {
        package struct Unjudged: Swift.Hashable {
            package let id: Swift.String
            package let classes: [Swift.String]

            package init(id: Swift.String, classes: [Swift.String] = []) {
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
#endif
