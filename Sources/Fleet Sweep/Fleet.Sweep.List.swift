#if Command
    import Byte
    package import Git
    package import JSON
    package import NIST_FIPS_180
    package import Fleet
    package import Sweep
    import Version

    extension Fleet.Sweep {
        package struct List: Swift.Sendable, Swift.Equatable {
            package let entries: [Entry]

            package init(_ entries: [Entry]) throws(Fleet.Error) {
                var names: Swift.Set<Swift.String> = []
                for entry in entries where !names.insert(entry.key).inserted {
                    throw .configuration("the list names \(entry.name) twice")
                }
                self.entries = entries.sorted { $0.name.utf8.lexicographicallyPrecedes($1.name.utf8) }
            }
        }
    }

    extension Fleet.Sweep.List {
        package init(json text: Swift.String) throws(Fleet.Error) {
            let document: JSON
            do throws(JSON.Error) { document = try JSON.parse(text) } catch { throw .configuration("the list is not JSON: \(error)") }
            guard let rows = document.array, !rows.isEmpty else { throw .configuration("the list names no repository") }
            var entries: [Entry] = []
            for row in rows { entries.append(try Entry(json: row)) }
            try self.init(entries)
        }

        package var text: Swift.String {
            "[\n" + entries.map { $0.json.serialize() }.joined(separator: ",\n") + "\n]\n"
        }

        package var digest: NIST.FIPS.`180`.Digest {
            NIST.FIPS.`180`.SHA256.digest(text.utf8.map(Byte.init(_:)))
        }

        package static func digest(_ text: Swift.String) throws(Fleet.Error) -> NIST.FIPS.`180`.Digest {
            guard text.utf8.count == 64, let digest = NIST.FIPS.`180`.Digest(hex: text) else {
                throw .configuration("\"\(text)\" is not the digest of a list")
            }
            return digest
        }

        package static func file(_ digest: NIST.FIPS.`180`.Digest) -> Swift.String { "lists/\(digest.hex).json" }

        package var repositories: [Entry] { entries.filter { $0.role != .package } }

        package var rows: [Swift.String] { entries.filter { $0.role == .row }.map(\.repository.name) }

        package var versions: [Swift.String: Swift.String] {
            entries.filter { $0.role == .package }.reduce(into: [:]) { $0[$1.key] = $1.sha.description }
        }

        package func replacing(_ name: Swift.String, with sha: Git.Object.ID) throws(Fleet.Error) -> Self {
            guard repositories.contains(where: { $0.name == name }) else { throw .configuration("the list holds no repository \(name)") }
            return try .init(entries.map { $0.name == name ? .init(name: name, sha: sha, role: $0.role, version: $0.version) : $0 })
        }
    }

    extension Fleet.Sweep.List {
        package var resolved: Swift.String {
            let pins = entries.filter { $0.role == .package }.map { entry in
                JSON.object([
                    ("identity", .string(entry.repository.name.lowercased())),
                    ("kind", .string("remoteSourceControl")),
                    ("location", .string("https://github.com/\(entry.name)")),
                    ("state", .object([("revision", .string(entry.sha.description))] + (entry.version.map { [("version", .string($0.description))] } ?? []))),
                ])
            }
            return JSON.object([("pins", .array(pins)), ("version", .number(3))]).serialize() + "\n"
        }

        package func key(of subject: Fleet.Sweep.Subject, compiler: Swift.String, machine: Swift.String, check: Swift.String) -> Swift.String {
            subject.measurement(resolved: subject.outside.isEmpty ? [:] : versions, compiler: compiler, machine: machine, check: check).key
        }

        package func departure(name: Swift.String, sha: Git.Object.ID?, outside: Swift.String) -> Swift.String? {
            guard let entry = repositories.first(where: { $0.repository.name == name }) else { return "the list does not hold \(name)" }
            if let sha, sha != entry.sha {
                return "\(name) was measured at \(sha.description.prefix(7)), not at the list's \(entry.sha.description.prefix(7))"
            }
            let versions = versions
            for (package, revision) in Fleet.Sweep.Stored.outside(outside).sorted(by: { $0.key < $1.key }) where revision != "unresolved" {
                guard let listed = versions[package.lowercased()] else { return "the list holds no version of \(package)" }
                guard listed == revision else { return "\(package) resolved to \(revision.prefix(7)), not to the list's \(listed.prefix(7))" }
            }
            return nil
        }

        package func held(_ line: JSON) -> JSON {
            guard Swift.String(line["state"]) != "notrun", let members = line.object,
                let departure = departure(
                    name: Swift.String(line["name"]),
                    sha: Git.Object.ID(rawValue: Swift.String(line["sha"])),
                    outside: Swift.String(line["measurement"]["outside"])
                )
            else { return line }
            return .object(
                members.map { key, value -> (Swift.String, JSON) in
                    switch key {
                    case "state": (key, .string("notrun"))
                    case "detail": (key, .string("not measured on the list: \(departure)"))
                    default: (key, value)
                    }
                }
            )
        }
    }

    extension Fleet.Sweep.List {
        package func changes(to after: Self) throws(Fleet.Error) -> [(before: Entry, after: Entry)] {
            let changed = zip(repositories, after.repositories).filter { $0.0 != $0.1 }
            guard repositories.count == after.repositories.count, rows == after.rows, !changed.isEmpty, changed.allSatisfy({ $0.0.name == $0.1.name })
            else { throw .configuration("the two lists are not one list before and after a change of the same repositories") }
            return changed.map { (before: $0.0, after: $0.1) }
        }

        package func compared(
            with after: Self,
            on platforms: [Swift.String],
            before results: [Swift.String: [Sweep::Sweep.Result]],
            after later: [Swift.String: [Sweep::Sweep.Result]]
        ) throws(Fleet.Error) -> [Sweep::Sweep.Comparison] {
            let changes = try changes(to: after)
            let dependents = repositories.filter { $0.role == .row }.map { row in
                func result(_ results: [Swift.String: [Sweep::Sweep.Result]], on platform: Swift.String) -> Sweep::Sweep.Result? {
                    results[platform]?.last { $0.name == row.repository.name && $0.owner == row.repository.owner }
                }
                return Sweep::Sweep.Comparison.Dependent(
                    name: row.repository.name,
                    owner: row.repository.owner,
                    measured: platforms.map { .init(platform: $0, before: result(results, on: $0), after: result(later, on: $0)) }
                )
            }
            return changes.map {
                .init(name: $0.before.repository.name, owner: $0.before.repository.owner, before: $0.before.sha, after: $0.after.sha, dependents: dependents)
            }
        }
    }
#endif
