#if Command && !os(Windows)
    import File_System
    import Git
    import Git_Client
    package import Rule
    package import Rule_Checkout
    import Rule_Manifest
    import Rule_Shell

    extension Rule.Delivery {
        package struct Work {
            package let checkout: Rule.Checkout
            package let files: [Swift.String]
        }
    }

    extension Rule.Delivery.Work {
        package static func written(_ paths: [Swift.String], origins: [Rule.Delivery.Origin]) -> [Self] {
            var folders: [Swift.String] = []
            var written: [Swift.String: (origin: Rule.Delivery.Origin, files: [Swift.String])] = [:]
            for path in paths where path.hasPrefix("/") && path.hasSuffix(".swift") {
                let parts = path.split(separator: "/")
                guard !parts.contains(where: { [".build", "DerivedData", "checkouts", "SourcePackages"].contains($0) }) else { continue }
                guard let origin = origin(of: path) ?? origins.filter({ path.hasPrefix($0.root + "/") }).max(by: { $0.root.count < $1.root.count })
                else { continue }
                let folder = folder(of: path, under: origin.root)
                if written[folder] == nil { folders.append(folder) }
                written[folder, default: (origin, [])].files.append(path)
            }
            return folders.compactMap { folder in
                written[folder].flatMap { Self($0.files, in: folder, origin: $0.origin) }
            }
        }

        private init?(_ files: [Swift.String], in folder: Swift.String, origin: Rule.Delivery.Origin) {
            guard let root = File.Path(checking: origin.root) else { return nil }
            let places = files.map { Rule.Checkout.Place(Swift.String($0.dropFirst(folder.count).dropFirst())) }
            self.init(
                checkout: Rule.Checkout(
                    reading: root,
                    repository: origin.repository,
                    folder: Git.Path(rawValue: Swift.String(folder.dropFirst(origin.root.count).dropFirst())),
                    targets: places.compactMap(\.target),
                    kinds: places.compactMap(\.kind)
                ),
                files: files
            )
        }

        private static func origin(of path: Swift.String) -> Rule.Delivery.Origin? {
            guard let root = Rule.Shell.ancestor(of: path, holding: ".git"), let place = File.Path(checking: root),
                let repository = Git.Client().origin(containing: place).flatMap(Rule.Delivery.owned)
            else { return nil }
            return .init(repository: repository, root: root)
        }

        private static func folder(of path: Swift.String, under root: Swift.String) -> Swift.String {
            let inside = path.dropFirst(root.count).split(separator: "/")
            let above = inside.prefix { !Rule.Checkout.Place.holds($0) }
            let place = above.count < inside.count ? ([root] + above.map(Swift.String.init) + ["-"]).joined(separator: "/") : path
            guard let folder = Rule.Shell.ancestor(of: place, holding: "Package.swift"),
                folder.hasPrefix(root + "/")
            else { return root }
            return folder
        }

        var name: Swift.String {
            let targets = checkout.targets.joined(separator: ", ")
            return targets.isEmpty ? checkout.repository.description : "\(checkout.repository) (\(targets))"
        }
    }
#endif
