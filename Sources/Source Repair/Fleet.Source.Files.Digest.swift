#if Command
    extension Fleet.Source.Files {
        package struct Digest: Hashable, Sendable {
            package let hex: Swift.String

            package init(_ hex: Swift.String) { self.hex = hex }
        }
    }
#endif
