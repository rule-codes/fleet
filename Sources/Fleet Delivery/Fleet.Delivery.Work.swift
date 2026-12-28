#if Command && !os(Windows)
    import File_System
    import Git
    import Git_Client
    package import Fleet
    package import Fleet_Checkout
    import Fleet_Manifest
    import Fleet_Shell

    extension Fleet.Delivery {
        package struct Work {
            package let checkout: Fleet.Checkout
            package let files: [Swift.String]
        }
    }

    extension Fleet.Delivery.Work {
        package static func written(_ paths: [Swift.String], origins: [Fleet.Delivery.Origin]) -> [Self] {
            var folders: [File.Directory] = []
            var written: [File.Directory: (origin: Fleet.Delivery.Origin, files: [Swift.String])] = [:]
            for path in paths where path.hasPrefix("/") && path.hasSuffix(".swift") {
                let parts = path.split(separator: "/")
                guard !parts.contains(where: { [".build", "DerivedData", "checkouts", "SourcePackages"].contains($0) }) else { continue }
                guard
                    let origin = origin(of: path)
                        ?? origins.filter({ path.hasPrefix($0.root.description + "/") })
                        .max(by: { $0.root.description.count < $1.root.description.count })
                else { continue }
                let folder = folder(of: path, under: origin.root)
                if written[folder] == nil { folders.append(folder) }
                written[folder, default: (origin, [])].files.append(path)
            }
            return folders.compactMap { folder in
                written[folder].map { Self($0.files, in: folder, origin: $0.origin) }
            }
        }

        private init(_ files: [Swift.String], in folder: File.Directory, origin: Fleet.Delivery.Origin) {
            let places = files.map { Fleet.Checkout.Place(Swift.String($0.dropFirst(folder.description.count).dropFirst())) }
            self.init(
                checkout: Fleet.Checkout(
                    reading: origin.root.path,
                    repository: origin.repository,
                    folder: Git.Path(rawValue: Swift.String(folder.description.dropFirst(origin.root.description.count).dropFirst())),
                    targets: places.compactMap(\.target),
                    kinds: places.compactMap(\.kind)
                ),
                files: files
            )
        }

        // swift-linter:disable:next raw concept
        // REASON: a file a command wrote, which may be no valid path and still has a repository above it
        private static func origin(of path: Swift.String) -> Fleet.Delivery.Origin? {
            guard let root = Fleet.Shell.ancestor(of: path, holding: ".git"), let place = File.Path(checking: root),
                let repository = Git.Client().origin(containing: place).flatMap(Fleet.Delivery.owned)
            else { return nil }
            return .init(repository: repository, root: .init(place))
        }

        // swift-linter:disable:next raw concept
        // REASON: a file a command wrote, which may be no valid path and still has a package above it
        private static func folder(of path: Swift.String, under directory: File.Directory) -> File.Directory {
            let root = directory.description
            let inside = path.dropFirst(root.count).split(separator: "/")
            let above = inside.prefix { !Fleet.Checkout.Place.holds($0) }
            let place = above.count < inside.count ? ([root] + above.map(Swift.String.init) + ["-"]).joined(separator: "/") : path
            guard let folder = Fleet.Shell.ancestor(of: place, holding: "Package.swift"),
                folder.hasPrefix(root + "/"), let package = File.Path(checking: folder)
            else { return directory }
            return .init(package)
        }

        var name: Swift.String {
            let targets = checkout.targets.joined(separator: ", ")
            return targets.isEmpty ? checkout.repository.description : "\(checkout.repository) (\(targets))"
        }
    }
#endif
