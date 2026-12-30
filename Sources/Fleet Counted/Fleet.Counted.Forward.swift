#if Command
    package import Fleet

    extension Fleet.Counted {
        package struct Forward: Sendable, Hashable {
            package let receiver: Swift.String?
            package let parts: [Part]
            package let takesFunction: Swift.Bool
        }
    }
#endif
