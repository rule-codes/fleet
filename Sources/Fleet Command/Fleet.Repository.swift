#if Command
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Fleet_Fork

    extension Fleet.Repository {
        static func origin(_ remote: Swift.String) throws(Fleet.Error) -> Fleet.Repository.Slug {
            guard let repository = Fleet.Repository.Slug(remote: remote) else {
                throw .repository("cannot tell the repository from origin's URL \(remote); expected …/owner/name")
            }
            return repository
        }

        static func forked(at root: Swift.String) -> Swift.Bool {
            do {
                let remote = try Git.Client().remote("origin", at: try File.Path(root))
                return try Self.origin(remote).owner.description == Fleet.forks
            } catch {
                return false
            }
        }

        static func isFork(_ row: Fleet.Inventory.Row?, of origin: Fleet.Repository.Slug) -> Swift.Bool {
            guard let upstream = row?.upstream.flatMap(Fleet.Fork.Closure.Upstream.init) else { return false }
            return upstream.repository.description.lowercased() == origin.description.lowercased()
        }

        static func present(
            _ origin: Fleet.Repository.Slug,
            in inventory: Fleet.Inventory
        ) throws(Fleet.Error) -> (repository: Fleet.Repository.Slug, line: Swift.String?) {
            if let row = inventory["\(origin)"] { return (row.repository, nil) }
            let holders = inventory.holders(of: origin.name).filter { !Self.isFork(inventory["\($0)"], of: origin) }
            guard let holder = holders.first else { return (origin, nil) }
            guard holders.count == 1 else {
                throw .repository(
                    "origin names \(origin), which rule.codes' inventory does not hold, and the inventory holds "
                        + "\(origin.name) under \(holders.count) owners: \(holders.map(\.description).joined(separator: ", ")); "
                        + "set origin to the repository's present address"
                )
            }
            return (
                holder,
                "rule codes lint: origin names \(origin); rule.codes' inventory holds \(origin.name) under "
                    + "\(holder.owner), so it lints as \(holder)"
            )
        }
    }
#endif
