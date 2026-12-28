#if Command
    internal import Fleet

    extension Fleet.Readme.Contract {
        package struct Template: Sendable, Hashable {
            package let text: Swift.String

            package init(_ text: Swift.String) {
                self.text = text
            }
        }
    }

    extension Fleet.Readme.Contract.Template: Swift.ExpressibleByStringLiteral {
        package init(stringLiteral value: Swift.String) {
            self.init(value)
        }
    }
#endif
