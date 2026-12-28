#if Command
    extension Fleet.Source.Artifact {
        package struct Digest: Hashable, Sendable {
            package let hex: Swift.String

            package init(_ hex: Swift.String) {
                self.hex = hex
            }
        }
    }

    extension Fleet.Source.Artifact.Digest: JSON.Coded {

        package static var coder: Coder { Coder() }
    }
#endif
