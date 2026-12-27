#if Command
    package import Rule

    extension Rule.Counted {
        package struct Forward: Sendable, Hashable {
            package let receiver: Swift.String
            package let parts: [Part]
        }
    }
#endif
