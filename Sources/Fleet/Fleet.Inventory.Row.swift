public import Cardinal
import Product_Macro

extension Fleet.Inventory {
    @Memberwise
    public struct Row: Swift.Sendable, Swift.Hashable {
        public let repository: Fleet.Repository.Slug
        @Default("")
        public let owner: Swift.String
        @Default("public")
        public let visibility: Swift.String
        @Default(false)
        public let archived: Swift.Bool
        @Default(nil)
        public let kind: Swift.String?
        @Default(nil)
        public let description: Swift.String?
        @Default(nil)
        public let readme: Swift.String?
        @Default([])
        public let platforms: [Swift.String]
        @Default(nil)
        public let embeddedTarget: Swift.String?
        @Default(nil)
        public let upstream: Swift.String?
        @Default(nil)
        public let matches: Swift.String?
        @Default(nil)
        public let baseline: Swift.String?
        @Default(nil)
        public let ci: Swift.String?
        @Default(nil)
        public let depth: Cardinal?
        @Default(nil)
        public let vendor: Swift.String?
        @Default(nil)
        public let clash: Swift.String?
        @Default([])
        public let later: [Later]
        @Default([])
        public let excludes: [Exclusion]
        @Default(false)
        public let platform: Swift.Bool
        @Default(nil)
        public let layer: Fleet.Repository.Layer?
        @Default([])
        public let takes: Swift.Set<Swift.String>
    }
}

extension Fleet.Inventory.Row {
    public var published: Swift.Bool { visibility == "public" }

    package var swept: Swift.Bool {
        guard published, !archived, repository.name != ".github", Fleet.swept.contains(repository.owner.description) else { return false }
        return repository.owner.description != Fleet.forks || upstream != nil
    }

    public var differences: [Swift.String] { excludes.compactMap { $0.difference } }
}
