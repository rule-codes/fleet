extension Fleet.Repository {
    public struct Slug: Swift.Sendable, Swift.Hashable {
        public let owner: Swift.String
        public let name: Swift.String

        public init(owner: Swift.String, name: Swift.String) {
            self.owner = owner
            self.name = name
        }

        public init?(_ text: some Swift.StringProtocol) {
            let parts = text.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
            self.init(owner: Swift.String(parts[0]), name: Swift.String(parts[1]))
        }
    }
}

extension Fleet.Repository.Slug: Swift.CustomStringConvertible {
    public var description: Swift.String { "\(owner)/\(name)" }
}

extension Fleet.Repository.Slug {
    public var fork: Self { .init(owner: Fleet.forks, name: "\(owner)-\(name)") }

    public var title: Swift.String? {
        guard owner == Fleet.interfaces else { return nil }
        let named = name.lowercased().split(separator: "-")
        if named.count == 2, named[1] == "api" { return Swift.String(named[0]) }
        var words = named.dropFirst()
        if words.last == "api" { words = words.dropLast() }
        return words.count > 1 ? words.joined() : nil
    }

    public var publication: [Swift.String]? {
        guard owner == Fleet.interfaces else { return nil }
        let words = name.lowercased().split(separator: "-").map(Swift.String.init)
        return words.last == "api" ? Swift.Array(words.dropLast()) : words
    }

    public var forks: [Self] { [fork, .init(owner: Fleet.forks, name: name)] }

    public static func isBSD3(_ licence: Swift.String) -> Swift.Bool {
        let words = licence.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return holds("redistributions of source code", in: words) && holds("neither the name", in: words)
    }

    private static func holds(_ phrase: Swift.String, in text: Swift.String) -> Swift.Bool {
        var rest = Swift.Substring(text)
        while !rest.isEmpty {
            if rest.starts(with: phrase) { return true }
            rest = rest.dropFirst()
        }
        return false
    }

    public func fork(licensed spdx: Swift.String?) -> Self {
        owner.lowercased() == "apple" || spdx == "BSD-3-Clause" ? .init(owner: Fleet.forks, name: name) : fork
    }
}

extension Fleet.Repository.Slug {
    public init?(remote: Swift.String) {
        var path = Swift.Substring(remote)
        var isHosted = false
        let scheme = "://"
        var rest = path
        while !rest.isEmpty, !rest.starts(with: scheme) { rest = rest.dropFirst() }
        if !rest.isEmpty {
            path = rest.dropFirst(scheme.count)
            isHosted = true
        }
        while path.hasSuffix("/") { path = path.dropLast() }
        if path.hasSuffix(".git") { path = path.dropLast(4) }
        let segments = path.split(whereSeparator: { $0 == "/" || $0 == ":" })
        guard segments.count >= (isHosted ? 3 : 2) else { return nil }
        self.init(segments.suffix(2).joined(separator: "/"))
    }
}
