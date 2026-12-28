#if Command
    import Fleet

    extension Fleet.Readme.Contract {
        struct Requirement: Sendable, Hashable {
            var name: Swift.String
            var symbol: Swift.String
            var parameters: [Swift.String]
        }
    }
#endif
