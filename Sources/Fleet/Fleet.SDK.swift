public import Product_Macro

extension Fleet {
    @Memberwise
    public struct SDK: Swift.Sendable, Swift.Hashable {
        public let url: Swift.String
        public let checksum: Swift.String
        public let archive: Swift.String
    }
}

extension Fleet.SDK {
    public var download: [Swift.String] {
        ["curl", "-sSfL", "--retry", "5", "--retry-all-errors", "--create-dirs", "-o", archive, url]
    }

    public var measurement: [Swift.String] {
        ["package", "compute-checksum", archive]
    }

    public var installation: [Swift.String] {
        ["sdk", "install", archive]
    }

    public func refusal(of measured: Swift.String) -> Swift.String? {
        if measured.split(whereSeparator: { $0.isNewline }).contains(where: { $0 == checksum }) { return nil }
        return "\(url) does not have the checksum \(checksum):\n\(measured)"
    }
}
