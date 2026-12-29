public import Fleet

extension Fleet.Checkout {
    public struct Place: Swift.Sendable, Swift.Hashable {
        public let target: Swift.String?
        public let kind: Fleet.Source.Kind?
    }
}

extension Fleet.Checkout.Place {
    // swift-linter:disable:next raw concept
    // REASON: a path as stated on the command line or written by a session, read by its components; it may be empty or name no file in a repository
    public init(_ path: Swift.String) {
        let parts = path.split(separator: "/")
        let name = parts.last ?? ""
        let held = parts.drop { !Self.holds($0) }
        guard let holder = held.first else {
            guard name.hasSuffix(".swift") else {
                self.init(target: nil, kind: nil)
                return
            }
            let isManifest = name == "Package.swift" || name.hasPrefix("Package@swift")
            self.init(target: nil, kind: isManifest ? .manifest : parts.dropLast().contains { $0.hasSuffix("Tests") } ? .test : .source)
            return
        }
        self.init(
            target: held.count > 2 ? held.dropFirst().first.map(Swift.String.init) : nil,
            kind: holder == "Tests" ? .test : .source
        )
    }

    public static func holds(_ component: some Swift.StringProtocol) -> Swift.Bool {
        component == "Sources" || component == "Tests"
    }
}
