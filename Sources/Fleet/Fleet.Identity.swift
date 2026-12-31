public import Git

extension Fleet {
    public struct Identity: Swift.Sendable, Swift.Hashable {
        public let commit: Git.Object.ID?

        public let listing: Swift.String

        public let resolved: Swift.String

        public let engine: Swift.String

        public init(commit: Git.Object.ID? = nil, listing: Swift.String = "", resolved: Swift.String = "", engine: Swift.String = "") {
            self.commit = commit
            self.listing = listing
            self.resolved = resolved
            self.engine = engine
        }
    }
}
