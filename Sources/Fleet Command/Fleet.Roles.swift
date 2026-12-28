#if Command
    import Fleet

    extension Fleet.Roles {
        static let help: Swift.String =
            "A local copy of census's roles (default: fetched from \(Fleet.Roles.location))."

        static func obtain(_ path: Swift.String) async throws(Fleet.Error) -> Self {
            try Self(Swift.Array(try await text(path).utf8))
        }

        static func text(_ path: Swift.String) async throws(Fleet.Error) -> Swift.String {
            try await Fleet.Inventory.text(path, from: location, as: "census's roles", option: "--roles")
        }
    }
#endif
