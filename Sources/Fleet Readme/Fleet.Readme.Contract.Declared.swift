#if Command
    import Fleet

    extension Fleet.Readme.Contract {
        struct Declared: Sendable, Hashable {
            var name: Swift.String
            var requirements: [Requirement]
        }
    }
#endif
