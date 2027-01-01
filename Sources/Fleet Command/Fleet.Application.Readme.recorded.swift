#if Command
    import File_System
    import JSON
    import Fleet
    import Fleet_Readme
    import Package
    import Version

    extension Fleet.Application.Readme {
        func fork(_ slug: Fleet::Fleet.Repository.Slug) async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            guard !local, released.isEmpty else {
                throw .configuration("the README of a fork is made of the inventory and names main; give neither --local nor --released")
            }
            let row = try await Fleet.Inventory.obtain(inventory)[repository]
            guard let stated = row?.upstream.flatMap({ Fleet::Fleet.Repository.Slug(remote: $0) }) else {
                guard check else { throw .configuration(Fleet::Fleet.Readme.Fork.unnamed) }
                print(json ? Fleet::Fleet.Readme.Fork.empty(slug).serialize() : "\(repository)\t\(Fleet::Fleet.Readme.Fork.unnamed)")
                return 0
            }
            let terms = try await terms()
            let record = original.isEmpty ? try await Self.recorded(stated) : try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(original))
            let manifest = Fleet::Fleet.Readme.Manifest(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("Package.swift")))
            var documents: [Fleet::Fleet.Readme.Fork.Document] = []
            for name in try Fleet.Application.Sweep.Graph.entries(of: ".") where Fleet::Fleet.Readme.Fork.Document.isNamed(name) {
                let path = try Fleet.Application.Compose.path(name)
                if File(path).stat.isFile { documents.append(.init(name: name, text: try Fleet.Application.Rename.text(at: path))) }
            }
            let matches = row?.matches
            let version = matches.flatMap(Version.Semantic.init(release:))
            guard matches == nil || version != nil else {
                throw .configuration("the inventory says \(slug) matches \(matches ?? ""), which is no semantic version")
            }
            let fork = Fleet::Fleet.Readme.Fork(
                repository: slug,
                original: try .init(json: record, stated: stated, fork: slug),
                version: version,
                documents: documents,
                product: manifest.libraries.first.map { .init(_unchecked: $0) },
                differences: row?.differences ?? []
            )
            let path = try Fleet.Application.Compose.path("README.md")
            let existing = File(path).stat.isFile ? try Fleet.Application.Rename.text(at: path) : nil
            let generated = fork.render(offer: terms, existing: existing)
            let findings = fork.findings(existing: existing, generated: generated)
            if check { return report(findings) }
            guard write else {
                print(generated, terminator: "")
                return 0
            }
            if let foreign = findings.first(where: { $0 != .differs }) { throw .configuration(foreign.message) }
            if existing != generated { try Fleet.Application.Rename.write(generated, to: path) }
            return 0
        }

        private static func recorded(_ original: Fleet::Fleet.Repository.Slug) async throws(Fleet::Fleet.Error) -> Swift.String {
            let place = Fleet::Fleet.Readme.Fork.Original.location(of: original)
            let answer = await Fleet.Application.Sweep.Claim.gh(["api", place])
            if answer.code == 0 { return answer.out }
            guard let record = try await fetched("https://api.github.com/\(place)", what: "what GitHub records of \(original)") else {
                throw .process("GitHub has no repository \(original), which the inventory names as the original")
            }
            return record
        }
    }
#endif
