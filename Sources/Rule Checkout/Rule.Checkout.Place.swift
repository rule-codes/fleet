package import Rule

extension Rule.Checkout {
    package struct Place: Swift.Sendable, Swift.Hashable {
        package let target: Swift.String?
        package let kind: Rule.Source.Kind?
    }
}

extension Rule.Checkout.Place {
    package init(_ path: Swift.String) {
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

    package static func holds(_ component: some Swift.StringProtocol) -> Swift.Bool {
        component == "Sources" || component == "Tests"
    }
}
