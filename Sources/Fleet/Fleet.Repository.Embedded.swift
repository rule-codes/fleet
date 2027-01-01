extension Fleet.Repository {
    public enum Embedded: Swift.Sendable, Swift.Hashable {
        case every
        case target(Swift.String)
    }
}

extension Fleet.Repository.Embedded: Swift.RawRepresentable {
    public init(rawValue: Swift.String) {
        self = rawValue == "*" ? .every : .target(rawValue)
    }

    public var rawValue: Swift.String {
        switch self {
        case .every: "*"
        case .target(let name): name
        }
    }
}

extension Fleet.Repository.Embedded {
    public init?(_ row: Fleet.Inventory.Row) {
        if let target = row.embeddedTarget, !target.isEmpty {
            self = .target(target)
        } else if row.kind == Fleet.Kind.atom.name || row.platforms.contains("embedded") {
            self = .every
        } else {
            return nil
        }
    }
}
