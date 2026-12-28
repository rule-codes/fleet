#if Command
    public import Fleet

    extension Fleet.Repository.Policy {
        public struct Body: Swift.Sendable, Swift.Hashable {
            public let name: Swift.String
            public let material: Swift.String
            public let marker: Swift.String
            public let notice: Swift.String?
            public let address: Swift.String
            public let unread: [Swift.String]
            public let prefix: Swift.String?
            public let citations: [Swift.String]
            public let files: [Swift.String]
        }
    }
#endif
