#if Command && !os(Windows)
    import IETF_RFC_9923
    package import Fleet

    extension Fleet {
        package enum Delivery {}
    }

    extension Fleet.Delivery {
        static let owners: Swift.Set<Swift.String> = Swift.Set(Fleet.organizations + ["coenttb"])
        static let limit = 28_000
        static let patience: Swift.Duration = .seconds(2)
        static let time: Swift.Duration = .milliseconds(3_500)
        static let least: Swift.Duration = .milliseconds(100)

        static func digest(_ text: Swift.String) -> Swift.String {
            let hex = Swift.String(IETF.RFC.`9923`.`FNV-1a`<Swift.UInt64>.hash(text.utf8), radix: 16)
            return Swift.String(("000000000000000" + hex).suffix(16))
        }

        static func owned(_ remote: Swift.String) -> Fleet.Repository.Slug? {
            guard let slug = Fleet.Repository.Slug(remote: remote), owners.contains(slug.owner.lowercased()) else { return nil }
            return slug
        }
    }
#endif
