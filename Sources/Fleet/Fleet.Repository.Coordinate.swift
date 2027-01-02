extension Fleet.Repository {
    public struct Coordinate: Swift.Hashable, Swift.Sendable {
        public let name: Swift.String
        public let kind: Fleet.Kind?

        public init(name: Swift.String, kind: Fleet.Kind? = nil) {
            self.name = name
            self.kind = kind
        }

        public init?(_ repository: Fleet::Fleet.Repository.Slug, in organization: Swift.String, kind: Fleet.Kind? = nil) {
            let components = repository.description.split(separator: "/", omittingEmptySubsequences: false)
            guard components.count == 2, !components[1].isEmpty, components[0] == organization
            else { return nil }
            self.init(name: Swift.String(components[1]), kind: kind)
        }
    }
}

extension Fleet.Repository.Coordinate {
    public static let variable: Swift.String = "RULE_REPOSITORY"

    public func slug(in organization: Swift.String) -> Fleet::Fleet.Repository.Slug { .init(owner: organization, name: name) }

    public static func bundle(kind: Swift.String) -> Swift.String {
        ["product", "instance", "host", "house", "film", "statute-composition"].contains(kind) ? "product" : "rule"
    }
}
