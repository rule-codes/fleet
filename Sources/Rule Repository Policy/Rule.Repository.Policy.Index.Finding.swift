#if Command
    import Product_Macro
    public import Rule

    extension Rule.Repository.Policy.Index {
        @Memberwise
        public struct Finding: Sendable, Hashable {
            public let code: Swift.String
            public let message: Swift.String
            public let refuses: Swift.Bool
        }
    }
#endif
