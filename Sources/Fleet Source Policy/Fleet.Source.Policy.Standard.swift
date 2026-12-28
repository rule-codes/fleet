#if Command
    internal import Fleet

    extension Fleet.Source.Policy {
        package struct Standard: Hashable, Sendable {
            package let identity: Swift.String

            package init(_ identity: Swift.String) {
                self.identity = identity
            }
        }
    }

    extension Fleet.Source.Policy.Standard {

        internal var sourceRoot: Swift.String {
            "Sources/\(identity)/"
        }
    }
#endif
