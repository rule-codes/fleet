import Product_Macro

extension Fleet.Inventory.Row {
    @Memberwise
    public struct Exclusion: Swift.Sendable, Swift.Hashable {
        public let what: [Swift.String]
        public let reason: Swift.String
        public let detail: Swift.String
        @Default(nil)
        public let kind: Swift.String?
        @Default(nil)
        public let platform: Swift.String?
    }
}

extension Fleet.Inventory.Row.Exclusion {
    public var difference: Swift.String? {
        kind.map { kind in "\(kind) `\(what.joined(separator: ", "))`\(platform.map { " on \($0)" } ?? ""): \(detail)" }
    }
}
