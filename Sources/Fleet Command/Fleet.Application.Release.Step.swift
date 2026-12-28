#if Command
    import JSON
    import Fleet

    extension Fleet.Application.Release {
        struct Step: Swift.Sendable, Swift.Hashable {
            let name: Swift.String
            let version: Swift.String
            let sha: Swift.String
            let release: Swift.String
        }
    }

    extension Fleet.Application.Release.Step {
        init(json: JSON) throws(Fleet::Fleet.Error) {
            self.init(
                name: Swift.String(json["name"]),
                version: Swift.String(json["version"]),
                sha: Swift.String(json["sha"]),
                release: Swift.String(json["release"])
            )
            guard ![name, version, sha, release].contains("") else { throw .configuration("a step lacks its name, version or commit: \(json.serialize())") }
        }

        var json: JSON {
            .object([("name", .string(name)), ("version", .string(version)), ("sha", .string(sha)), ("release", .string(release))])
        }

        static func text(_ steps: [Self]) -> Swift.String {
            "[\n" + steps.map { $0.json.serialize() }.joined(separator: ",\n") + "\n]\n"
        }

        static func steps(at file: Swift.String) throws(Fleet::Fleet.Error) -> [Self] {
            try (try Fleet.Application.Sweep.read(file).array ?? []).map { json throws(Fleet::Fleet.Error) in try Self(json: json) }
        }
    }
#endif
