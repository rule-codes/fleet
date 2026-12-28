#if Command
    internal import Fleet

    extension Fleet.Reason {
        package struct Digest: Sendable, Hashable {
            package let rawValue: Swift.String

            package init(_ text: Swift.String) {
                self.rawValue = text
            }
        }
    }

    extension Fleet.Reason.Digest: Swift.ExpressibleByStringLiteral {
        package init(stringLiteral value: Swift.String) {
            self.init(value)
        }
    }

    extension Fleet.Reason.Digest: Swift.CustomStringConvertible {
        package var description: Swift.String { rawValue }
    }
#endif
