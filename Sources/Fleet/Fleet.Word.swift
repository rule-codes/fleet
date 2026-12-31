extension Fleet {
    public struct Word: Swift.Sendable, Swift.Hashable {
        public let text: Swift.String

        public init(_ text: some Swift.StringProtocol) {
            self.text = Swift.String(text)
        }
    }
}

extension Fleet.Word: Swift.CustomStringConvertible {
    public var description: Swift.String { text }
}

extension Fleet.Word: Swift.ExpressibleByStringLiteral {
    public init(stringLiteral value: Swift.String) {
        self.init(value)
    }
}
