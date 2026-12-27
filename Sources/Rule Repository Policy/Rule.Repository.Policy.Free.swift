#if Command
    public import Rule

    extension Rule.Repository.Policy {
        public struct Free: Swift.Sendable, Swift.Hashable {
            public let material: Swift.String
            public let address: Swift.String
            public let isRead: Swift.Bool
        }
    }

    extension Rule.Repository.Policy.Free {
        public static let all: [Rule.Repository.Policy.Free] = [
            .init(material: "codes of ISO 3166, 4217, 639 and 15924 (not the paid files)", address: "https://www.iso.org/iso-4217-currency-codes.html", isRead: false),
            .init(material: "registries of IANA (CC0)", address: "https://www.iana.org/help/licensing-terms", isRead: false),
            .init(material: "the tz database (public domain)", address: "https://github.com/eggert/tz/blob/main/LICENSE", isRead: true),
        ]
    }
#endif
