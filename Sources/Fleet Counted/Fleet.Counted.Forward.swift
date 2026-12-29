#if Command
    package import Fleet

    extension Fleet.Counted {
        package struct Forward: Sendable, Hashable {
            /// The stored property the call goes to, or none for an initializer of `GraphQL.Choice`.
            package let receiver: Swift.String?
            package let parts: [Part]
            /// Whether the call takes a function, whose context a generic method allocates once more.
            package let takesFunction: Swift.Bool
        }
    }
#endif
