#if Command
    import Async_Fanout
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Tag {
        func swept() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let release = try Release(repositories, version: version)
            guard release.names.count == 1 else {
                throw .configuration("--sweep takes one repository: the snapshot is that package and every package it depends on")
            }
            guard !closed else { throw .configuration("--sweep builds nothing, so it does not go with --closed") }
            let built = try Swept(
                try await Fleet.Inventory.text(checks, from: Swept.location, as: "census's checks", option: "--checks")
            )
            let read = try await read(release, beneath: .row, built: built, in: try Self.root(into))
            var reasons: [Swift.String: [Swift.String]] = [:]
            for pin in read.snapshot where pin.role == .row {
                reasons[pin.name] = built.reasons(pin.name, at: pin.sha) + (read.reasons[pin.name] ?? [])
            }
            let table = Table(snapshot: read.snapshot, takes: read.takes, reasons: reasons)
            for line in table.lines { print(line) }
            print("dry run: no tag was made")
            return table.wanted.allSatisfy(\.may) ? 0 : 1
        }

        func read(
            _ release: Release,
            beneath role: Pin.Role,
            built: Swept? = nil,
            in root: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Reading {
            let fleet = "\(root)/fleet"
            let (snapshot, members) = try await Self.snapshot(of: release, beneath: role, built: built, in: fleet)
            _ = try await Self.list(snapshot, of: members, in: root)
            print("snapshot: \(snapshot.count) commits, \(release.names.count) of the set, in \(root)/snapshot.json")
            let rowNames = Swift.Set(snapshot.lazy.filter { $0.role == .row }.map(\.name))
            let rows = members.filter { rowNames.contains("\($0.name)") }
            let manifests = try await Release.check(rows, as: Release.form(of: snapshot), known: try Release.known(snapshot), in: fleet, into: "\(root)/manifests")
            return .init(
                snapshot: snapshot,
                members: members,
                takes: Swift.Dictionary(
                    members.map { ("\($0.name)", $0.remotes(in: Fleet.organization)) },
                    uniquingKeysWith: { first, _ in first }
                ),
                reasons: manifests.merging(try await breaks(snapshot)) { $0 + $1 }
            )
        }

        func breaks(_ snapshot: [Pin]) async throws(Fleet::Fleet.Error) -> [Swift.String: [Swift.String]] {
            guard !Takers.breaking(in: snapshot).isEmpty else { return [:] }
            let takers = try Takers(
                try await Fleet.Inventory.text(catalogue, from: Fleet.Inventory.catalogue, as: "census's catalogue", option: "--catalogue")
            )
            for note in takers.notes(on: snapshot) { print(note) }
            return takers.reasons(of: snapshot)
        }

        static func snapshot(
            of release: Release,
            beneath role: Pin.Role,
            built: Swept? = nil,
            in fleet: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (pins: [Pin], members: [Fleet::Fleet.Composition.Member]) {
            Fleet.Application.Sweep.remove(fleet)
            try Fleet.Application.Compose.make(fleet)
            var snapshot: [Pin] = []
            var members: [Fleet::Fleet.Composition.Member] = []
            var names = release.names
            while !names.isEmpty {
                var pins: [Pin] = []
                for (name, listing) in zip(names, try await listings(of: names)) {
                    pins.append(try release.pin(name, in: listing, beneath: role, built: built?.head(of: name)))
                }
                snapshot += pins
                members += try await Self.members(pins, in: fleet)
                names = Self.absent(among: members, pinned: snapshot, counting: role == .outside)
            }
            return (snapshot, members)
        }

        private static func listings(of names: [Swift.String]) async throws(Fleet::Fleet.Error) -> [Listing] {
            let read: [Swift.Result<Listing, Fleet::Fleet.Error>] = await Async.Fanout(jobs: 16).map(names) { name in
                do throws(Fleet::Fleet.Error) {
                    return .success(try await listing(of: name))
                } catch {
                    return .failure(error)
                }
            }
            var listings: [Listing] = []
            for result in read {
                switch result {
                case .success(let listing): listings.append(listing)
                case .failure(let error): throw error
                }
            }
            return listings
        }

        private static func listing(of name: Swift.String) async throws(Fleet::Fleet.Error) -> Listing {
            let address = "https://github.com/\(Fleet.organization)/\(name)"
            let listed = try await Fleet.Application.Sweep.Lint.run(["git", "ls-remote", address, "refs/heads/main", "refs/tags/*"])
            guard listed.code == 0, let listing = Listing(listed.out) else {
                throw .repository("cannot read the tags and the head of main of \(address): \(Fleet.Application.Sweep.Lint.first(listed.err))")
            }
            return listing
        }
    }
#endif
