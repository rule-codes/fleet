#if Command
    import Product_Macro
    public import Fleet

    extension Fleet.Repository.Policy.Index {
        @Memberwise
        public struct Finding: Sendable, Hashable {
            public let code: Swift.String
            public let message: Swift.String
            public let refuses: Swift.Bool
        }
    }
#endif
