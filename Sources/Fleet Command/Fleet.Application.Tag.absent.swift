#if Command
    import NIST_FIPS_180
    import Console
    import File_System
    import JSON
    import Fleet
    import Fleet_Compare
    import Fleet_Composition
    import Fleet_Counted
    import Fleet_Sweep
    import Version

    extension Fleet.Application.Tag {
        static func absent(among members: [Fleet::Fleet.Composition.Member], pinned: [Pin], counting: Swift.Bool) -> [Swift.String] {
            let absent = Fleet::Fleet.Composition.absences(among: members, organization: Fleet.organization).map(\.name)
            guard counting else { return absent }
            let held = Swift.Set(pinned.map(\.name) + absent)
            return absent + Fleet::Fleet.Counted.Scratch.measuring.filter { !held.contains($0) }
        }

        static func list(
            _ snapshot: [Pin],
            of members: [Fleet::Fleet.Composition.Member],
            in root: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.List {
            var entries: [Fleet::Fleet.Sweep.List.Entry] = []
            for pin in snapshot { entries.append(try pin.entry) }
            entries += try await packages(of: members, in: "\(root)/resolution")
            let list = try Fleet::Fleet.Sweep.List(entries)
            try Fleet.Application.Compose.write(list.text, at: "\(root)/snapshot.json")
            print("the snapshot's digest is \(list.digest.hex), with \(list.versions.count) packages from outside")
            return list
        }

        static func packages(
            of members: [Fleet::Fleet.Composition.Member],
            in folder: Swift.String,
            cache: Swift.String? = nil
        ) async throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Sweep.List.Entry] {
            switch try await resolution(of: members, in: folder, cache: cache) {
            case .success(let packages): return packages
            case .failure(let refusal): throw .process("the packages do not resolve together: \(refusal.text)")
            }
        }

        static func resolution(
            of members: [Fleet::Fleet.Composition.Member],
            in folder: Swift.String,
            cache: Swift.String? = nil
        ) async throws(Fleet::Fleet.Error) -> Swift.Result<[Fleet::Fleet.Sweep.List.Entry], Refusal> {
            Fleet.Application.Sweep.remove(folder)
            try Fleet.Application.Compose.make(folder)
            let directory = File.Directory(try Fleet.Application.Compose.path(folder))
            let composition = try Fleet::Fleet.Composition(members, traits: .declared, deprecations: .stated)
            try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in try composition.write(into: directory) }
            let resolved = try await Fleet.Application.Sweep.Lint.run(
                ["swift", "package", "resolve", "--package-path", folder] + (cache.map { ["--cache-path", $0] } ?? [])
            )
            guard resolved.code == 0 else { return .failure(.init(text: resolved.err)) }
            let file = try Fleet.Application.Compose.path("\(folder)/Package.resolved")
            return File(file).stat.isFile ? .success(try packages(in: try Fleet::Fleet.Composition.text(at: file))) : .success([])
        }

        static func packages(in resolved: Swift.String) throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Sweep.List.Entry] {
            let pins = try Fleet::Fleet.Compare.Pins(json: resolved)
            let organizations = Swift.Set(Fleet.organizations.map { $0.lowercased() })
            return try pins.pins.sorted { "\($0.key)" < "\($1.key)" }.map { slug, pin throws(Fleet::Fleet.Error) in
                if pin.version == nil {
                    guard !organizations.contains(slug.owner) else {
                        throw .configuration("\(slug) resolved to no version, so no list can hold it: it is a repository of the fleet that the list does not hold")
                    }
                    guard !pin.isBranch else {
                        throw .configuration("\(slug) resolved to no version, so no list can hold it: it is held by a branch, which moves")
                    }
                }
                return .init(name: "\(slug)", sha: pin.revision, role: .package, version: pin.version)
            }
        }
    }
#endif
