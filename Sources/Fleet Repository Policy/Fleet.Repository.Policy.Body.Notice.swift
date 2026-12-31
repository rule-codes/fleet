#if Command
    public import Fleet

    extension Fleet.Repository.Policy.Body {
        public struct Notice: Swift.Sendable, Swift.Hashable {
            public let material: Swift.String
            public let text: Swift.String
            public let address: Swift.String
            public let read: Swift.String
        }
    }
#endif
