#if Command
    import File_System
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Release.Evidence {
        struct Part: Swift.Sendable {
            let owner: Swift.String
            let name: Swift.String
            let version: Swift.String
            let sha: Swift.String
            let checkout: Swift.String
            let isReleased: Swift.Bool
            let dependencies: [Swift.String]
        }
    }

    extension Fleet.Application.Release.Evidence.Part {
        init(
            owner: Swift.String,
            name: Swift.String,
            version: Swift.String,
            sha: Swift.String,
            checkout: Swift.String,
            isReleased: Swift.Bool
        ) throws(Fleet::Fleet.Error) {
            let manifest = "\(checkout)/Package.swift"
            var addresses: [Swift.String] = []
            if File.System.Stat.exists(at: try Fleet.Application.Compose.path(manifest)) {
                let directory = File.Directory(try Fleet.Application.Compose.path(checkout))
                addresses = try Fleet::Fleet.Composition.Member(checkout: directory).addresses
            }
            self.init(
                owner: owner,
                name: name,
                version: version,
                sha: sha,
                checkout: checkout,
                isReleased: isReleased,
                dependencies: Swift.Set(addresses.map(Self.key(of:))).sorted()
            )
        }

        var key: Swift.String { "\(owner)/\(name)".lowercased() }

        static func key(of address: Swift.String) -> Swift.String {
            var names = address.lowercased().split(separator: "/").suffix(2).map(Swift.String.init)
            if let last = names.popLast() { names.append(last.hasSuffix(".git") ? Swift.String(last.dropLast(4)) : last) }
            return names.joined(separator: "/")
        }
    }
#endif
