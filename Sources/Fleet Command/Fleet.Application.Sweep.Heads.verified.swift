#if Command
    import Console
    import Environment
    import Git
    import NIST_FIPS_180
    import Fleet
    import Fleet_Sweep

    extension Fleet.Application.Sweep.Heads {
        func listed() async throws(Fleet::Fleet.Error) -> [Entry] {
            guard at.isEmpty else { throw .configuration("--list and --at do not go together: a list with another commit is another list") }
            let named = Environment.read("GITHUB_REPOSITORY") ?? ""
            let repository = named.isEmpty ? "\(Fleet.organization)/.github" : named
            let digest = try Fleet::Fleet.Sweep.List.digest(list)
            let kept = try await Self.raw(Fleet::Fleet.Sweep.List.file(digest), of: repository)
            let list = try Self.verified(kept, as: digest)
            let folder = Self.directory(of: into)
            try Fleet.Application.Compose.make(folder)
            try Fleet.Application.Compose.write(list.text, at: "\(folder)/\(Fleet.Application.Sweep.Listing.file)")
            let held = Swift.Set(list.repositories.map(\.repository.name))
            let unknown = Fleet.Application.Sweep.Part.names([only ?? ""]).filter { !held.contains($0) }
            guard unknown.isEmpty else { throw .configuration("--only names \(unknown.joined(separator: ", ")), which the list does not hold") }
            for file in await Self.results(of: repository) {
                let text = try await Self.raw("\(Fleet.Application.Sweep.Listing.folder)/\(file)", of: repository)
                try Fleet.Application.Compose.write(text, at: "\(folder)/\(Fleet.Application.Sweep.Listing.folder)-\(file)")
            }
            print("the list \(self.list): \(list.repositories.count) repositories, \(list.rows.count) of them rows, \(list.versions.count) packages from outside")
            return Self.entries(of: list)
        }

        static func verified(_ text: Swift.String, as digest: NIST.FIPS.`180`.Digest) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.List {
            let list = try Fleet::Fleet.Sweep.List(json: text)
            guard list.digest == digest else { throw .configuration("the list kept as \(digest.hex) has the digest \(list.digest.hex)") }
            return list
        }

        static func entries(of list: Fleet::Fleet.Sweep.List) -> [Entry] {
            list.repositories.map { .init(name: $0.repository.name, owner: $0.repository.owner, sha: $0.sha.description) }
        }

        func tools() async throws(Fleet::Fleet.Error) -> [Entry] {
            var tools: [Entry] = []
            for pin in pins where !pin.contains("=") || pin.hasSuffix("=") {
                let name = Swift.String(pin.prefix { $0 != "=" })
                let sha = try await Self.gh(["api", "repos/\(Fleet.organization)/\(name)/commits/main", "--jq", ".sha"])
                tools.append(.init(name: name, owner: Fleet.organization, sha: Swift.String(sha.filter { !$0.isWhitespace })))
            }
            return tools
        }

        private static func raw(_ file: Swift.String, of repository: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            try await gh(["api", "-H", "Accept: application/vnd.github.raw", "repos/\(repository)/contents/\(file)?ref=sweeps"])
        }

        private static func results(of repository: Swift.String) async -> [Swift.String] {
            do throws(Fleet::Fleet.Error) {
                let names = try await gh(["api", "repos/\(repository)/contents/\(Fleet.Application.Sweep.Listing.folder)?ref=sweeps", "--jq", ".[].name"])
                return names.split(separator: "\n").map(Swift.String.init).filter { $0.hasSuffix(".jsonl") }
            } catch {
                Console.Output.error("no result is kept for lists: \(error)\n")
                return []
            }
        }
    }
#endif
