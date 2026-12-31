#if Command
    public import Fleet

    extension Fleet.Repository.Policy {
        public struct Free: Swift.Sendable, Swift.Hashable {
            public let material: Swift.String
            public let address: Swift.String
            public let read: Swift.String?
        }
    }

    extension Fleet.Repository.Policy.Free {
        public static let all: [Fleet.Repository.Policy.Free] = [
            .init(material: "codes of ISO 3166, 4217, 639-1, 639-2 and 15924 (not the paid files)", address: "https://www.iso.org/iso-4217-currency-codes.html", read: nil),
            .init(material: "registries of IANA (CC0)", address: "https://www.iana.org/help/licensing-terms", read: "2026-12-31"),
            .init(material: "the tz database (public domain)", address: "https://github.com/eggert/tz/blob/main/LICENSE", read: "2026-12-27"),
        ]
    }
#endif
