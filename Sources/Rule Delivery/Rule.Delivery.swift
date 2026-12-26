#if Command && !os(Windows)
    import IETF_RFC_9923
    package import Rule

    extension Rule {
        package enum Delivery {}
    }

    extension Rule.Delivery {
        static let owners: Swift.Set<Swift.String> = Swift.Set(Rule.organizations + ["coenttb"])
        static let limit = 28_000
        static let patience: Swift.Duration = .seconds(2)
        static let time: Swift.Duration = .milliseconds(3_500)
        static let least: Swift.Duration = .milliseconds(100)

        static func digest(_ text: Swift.String) -> Swift.String {
            let hex = Swift.String(IETF.RFC.`9923`.`FNV-1a`<Swift.UInt64>.hash(text.utf8), radix: 16)
            return Swift.String(repeating: "0", count: 16 - hex.count) + hex
        }

        static func owned(_ remote: Swift.String) -> Rule.Repository.Slug? {
            guard let slug = Rule.Repository.Slug(remote: remote), owners.contains(slug.owner.lowercased()) else { return nil }
            return slug
        }
    }
#endif
