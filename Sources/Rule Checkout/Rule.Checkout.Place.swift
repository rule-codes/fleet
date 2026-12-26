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
        guard let holder = parts.firstIndex(where: Self.holds) else {
            guard name.hasSuffix(".swift") else {
                self.init(target: nil, kind: nil)
                return
            }
            let isManifest = name == "Package.swift" || name.hasPrefix("Package@swift")
            self.init(target: nil, kind: isManifest ? .manifest : parts.dropLast().contains { $0.hasSuffix("Tests") } ? .test : .source)
            return
        }
        self.init(
            target: holder + 2 < parts.count ? Swift.String(parts[holder + 1]) : nil,
            kind: parts[holder] == "Tests" ? .test : .source
        )
    }

    package static func holds(_ component: some Swift.StringProtocol) -> Swift.Bool {
        component == "Sources" || component == "Tests"
    }
}
