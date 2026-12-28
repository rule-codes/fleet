#if Command
    internal import Fleet

    extension Fleet.Counted {
        package struct Requirement: Sendable, Hashable {
            package let subject: Swift.String
            package let protocols: [Swift.String]
            package let same: Swift.String?
            package let within: [Swift.String]

            package init(subject: Swift.String, protocols: [Swift.String] = [], same: Swift.String? = nil, within: [Swift.String] = []) {
                self.subject = subject
                self.protocols = protocols
                self.same = same
                self.within = within
            }
        }
    }

    extension Fleet.Counted.Requirement {

        static let unstated = "2"
    }
#endif
