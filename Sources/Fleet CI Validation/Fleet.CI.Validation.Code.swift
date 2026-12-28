#if Command
    import Fleet

    import struct Swift.String

    extension Fleet.CI.Validation {
        package struct Code: Sendable, Hashable, ExpressibleByStringLiteral, CustomStringConvertible {
            package let description: String

            package init(stringLiteral value: String) { self.description = value }
        }
    }
#endif
