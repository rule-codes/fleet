public import Git
import Product_Macro

extension Fleet {
    @Memberwise
    // UNFROZEN: what an instance says of itself will grow
    public struct Instance: Swift.Sendable, Swift.Hashable {
        @Default("")
        public let organization: Swift.String
        @Default("")
        public let interfaces: Swift.String
        @Default("")
        public let forks: Swift.String
        @Default("")
        public let products: Swift.String
        @Default([])
        public let others: [Swift.String]
        @Default([])
        public let accounts: [Swift.String]
        @Default(Git.Commit.Author(name: "", address: ""))
        public let author: Git.Commit.Author
        @Default([:])
        public let gitignores: [Fleet.Repository.Slug: Swift.String]
        @Default([])
        public let prose: Swift.Set<Fleet.Repository.Slug>
    }
}

extension Fleet.Instance {
    @TaskLocal package static var current: Fleet.Instance = .init()

    public var organizations: [Swift.String] { swept + Self.stated(others) }

    public var swept: [Swift.String] { Self.stated([organization, interfaces, products, forks]) }

    public var owners: [Swift.String] { organizations + accounts }

    package static func stated(_ names: [Swift.String]) -> [Swift.String] { names.filter { !$0.isEmpty } }
}
