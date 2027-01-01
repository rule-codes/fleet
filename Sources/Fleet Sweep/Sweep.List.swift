#if Command
    import Byte
    package import Git
    package import JSON
    package import NIST_FIPS_180
    package import Fleet
    package import Sweep
    import Version

    extension Sweep::Sweep.List {
        package init(parsing text: Swift.String) throws(Fleet.Error) {
            let document: JSON
            do throws(JSON.Error) { document = try JSON.parse(text) } catch { throw .configuration("the list is not JSON: \(error)") }
            do throws(Sweep::Sweep.List.Error) { try self.init(json: document) } catch { throw .configuration("\(error)") }
        }

        package init(listing entries: [Entry]) throws(Fleet.Error) {
            do throws(Sweep::Sweep.List.Error) { try self.init(entries) } catch { throw .configuration("\(error)") }
        }

        package static func digest(_ text: Swift.String) throws(Fleet.Error) -> NIST.FIPS.`180`.Digest {
            guard text.utf8.count == 64, let digest = NIST.FIPS.`180`.Digest(hex: text) else {
                throw .configuration("\"\(text)\" is not the digest of a list")
            }
            return digest
        }

        package static func file(_ digest: NIST.FIPS.`180`.Digest) -> Swift.String { "lists/\(digest.hex).json" }

        package var rows: [Swift.String] { entries.filter { $0.role == .row }.map(\.slug.name) }

        package var versions: [Swift.String: Swift.String] {
            entries.filter { $0.role == .package }.reduce(into: [:]) { $0[$1.name.lowercased()] = $1.commit.description }
        }

        package func replacing(_ name: Swift.String, with sha: Git.Object.ID) throws(Fleet.Error) -> Self {
            guard repositories.contains(where: { $0.name == name }) else { throw .configuration("the list holds no repository \(name)") }
            return try .init(listing: entries.map { $0.name == name ? .init(name: name, commit: sha, role: $0.role, version: $0.version) : $0 })
        }
    }

    extension Sweep::Sweep.List {
        package var resolved: Swift.String {
            let pins = entries.filter { $0.role == .package }.map { entry in
                JSON.object([
                    ("identity", .string(entry.slug.name.lowercased())),
                    ("kind", .string("remoteSourceControl")),
                    ("location", .string("https://github.com/\(entry.name)")),
                    ("state", .object([("revision", .string(entry.commit.description))] + (entry.version.map { [("version", .string($0.description))] } ?? []))),
                ])
            }
            return JSON.object([("pins", .array(pins)), ("version", .number(3))]).serialize() + "\n"
        }

        package func key(of subject: Fleet.Sweep.Subject, compiler: Swift.String, machine: Swift.String, check: Swift.String) -> Swift.String {
            subject.measurement(resolved: subject.outside.isEmpty ? [:] : versions, compiler: compiler, machine: machine, check: check).key
        }

        package func departure(name: Swift.String, sha: Git.Object.ID?, outside: Swift.String) -> Swift.String? {
            guard let entry = repositories.first(where: { $0.slug.name == name }) else { return "the list does not hold \(name)" }
            if let sha, sha != entry.commit {
                return "\(name) was measured at \(sha.description.prefix(7)), not at the list's \(entry.commit.description.prefix(7))"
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

    extension Sweep::Sweep.List {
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
                    results[platform]?.last { $0.name == row.slug.name && $0.owner == row.slug.owner }
                }
                return Sweep::Sweep.Comparison.Dependent(
                    name: row.slug.name,
                    owner: row.slug.owner,
                    measured: platforms.map { .init(platform: $0, before: result(results, on: $0), after: result(later, on: $0)) }
                )
            }
            return changes.map {
                .init(name: $0.before.slug.name, owner: $0.before.slug.owner, before: $0.before.commit, after: $0.after.commit, dependents: dependents)
            }
        }
    }
#endif
