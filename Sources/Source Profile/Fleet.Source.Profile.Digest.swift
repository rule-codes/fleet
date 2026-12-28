#if Command
    extension Fleet.Source.Profile {
        package struct Digest: Hashable, Sendable {
            package let hex: Swift.String

            package init(_ hex: Swift.String) {
                self.hex = hex
            }
        }
    }

    extension Fleet.Source.Profile.Digest: JSON.Coded {

        package static var coder: Coder { Coder() }
    }
#endif
