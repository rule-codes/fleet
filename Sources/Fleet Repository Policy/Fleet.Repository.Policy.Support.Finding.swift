#if Command
    import Product_Macro
    public import Fleet

    extension Fleet.Repository.Policy.Support {
        @Memberwise
        public struct Finding: Sendable, Hashable {
            public let target: Swift.String
            public let dependency: Swift.String
        }
    }
#endif
