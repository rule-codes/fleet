#if Command
    public import Lint_Place
    import Product_Macro

    extension Lint {
        @Memberwise
        public struct Word: Sendable, Hashable {
            public let meaning: Swift::String
            public let word: Swift::String
            @Default([])
            public let members: [Swift::String]
            @Default([])
            public let labels: [Swift::String]
            @Default([])
            public let cases: [Swift::String]
            @Default([])
            public let types: [Swift::String]
        }
    }
#endif
