#if Command
    import File_System
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Git
    import Version

    extension Fleet.Application.Release {
        enum Evidence {}
    }

    extension Fleet.Application.Release.Evidence {
        static func write(
            for steps: [Fleet.Application.Release.Step],
            of list: Fleet::Fleet.Sweep.List,
            in root: Swift.String,
            site: Swift.String,
            against: Swift.String
        ) async throws(Fleet::Fleet.Error) {
            var parts: [Swift.String: Part] = [:]
            var released: [Part] = []
            for step in steps {
                let part = try Part(
                    owner: Fleet.organization,
                    name: step.name,
                    version: step.version,
                    sha: step.sha,
                    checkout: "\(root)/fleet/\(step.name)",
                    isReleased: true
                )
                parts[part.key] = part
                released.append(part)
            }
            for entry in list.entries where entry.role != .row {
                let into = "\(root)/taken/\(entry.repository.owner)"
                try await Fleet.Application.Sweep.fetch(entry.repository.name, at: .init(sha: entry.sha.description, owner: entry.repository.owner), into: into, site: site)
                let part = try Part(
                    owner: entry.repository.owner,
                    name: entry.repository.name,
                    version: entry.version?.description ?? "",
                    sha: entry.sha.description,
                    checkout: "\(into)/\(entry.repository.name)",
                    isReleased: entry.role != .package
                )
                parts[part.key] = part
            }
            var outside: [Copies.Source] = []
            for part in parts.values.sorted(by: { $0.key < $1.key }) where !part.isReleased {
                outside.append(try .init(name: "\(part.owner)/\(part.name)", version: part.version, sha: part.sha, under: part.checkout))
            }
            if !against.isEmpty {
                for directory in try Fleet.Application.Allocations.folders(of: against) {
                    let name = Swift.String(directory.split(separator: "/").last ?? "")
                    outside.append(try .init(name: name, version: "", sha: "", under: directory))
                }
            }
            let index = Copies.Index(outside)
            for part in released {
                let folder = "\(root)/evidence/\(part.name)/\(part.version)"
                Fleet.Application.Sweep.remove(folder)
                try Fleet.Application.Compose.make(folder)
                let history = try await History(part, site: site)
                try Fleet.Application.Compose.write(try Bill.text(of: part, among: parts, history: history), at: "\(folder)/parts.spdx.json")
                try Fleet.Application.Compose.write(try index.text(of: part), at: "\(folder)/copies.json")
                try Fleet.Application.Compose.write(history.statement(of: part), at: "\(folder)/authorship.md")
            }
        }
    }
#endif
