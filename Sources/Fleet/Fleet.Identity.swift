extension Fleet {
    public struct Identity: Swift.Sendable, Swift.Hashable {
        public let commit: Swift.String

        public let listing: Swift.String

        public let resolved: Swift.String

        public let engine: Swift.String

        public init(commit: Swift.String = "", listing: Swift.String = "", resolved: Swift.String = "", engine: Swift.String = "") {
            self.commit = commit
            self.listing = listing
            self.resolved = resolved
            self.engine = engine
        }
    }
}
