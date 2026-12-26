#if Command && !os(Windows)
    import Byte
    import Git
    import Git_Client
    import Package_Manager_Model
    import Path
    import Rule
    import Rule_Checkout
    import Rule_Shell

    extension Rule.Checkout {
        static func written(_ paths: [Swift.String], origins: [Rule.Delivery.Origin]) -> [Self] {
            var folders: [Swift.String] = []
            var works: [Swift.String: Self] = [:]
            for path in paths where path.hasPrefix("/") && path.hasSuffix(".swift") {
                let parts = path.split(separator: "/")
                guard !parts.contains(where: { [".build", "DerivedData", "checkouts", "SourcePackages"].contains($0) }) else { continue }
                guard let origin = origin(of: path) ?? origins.filter({ path.hasPrefix($0.root + "/") }).max(by: { $0.root.count < $1.root.count })
                else { continue }
                let folder = folder(of: path, under: origin.root)
                let place = Place(Swift.String(path.dropFirst(folder.count + 1)))
                let known = works[folder]
                if known == nil { folders.append(folder) }
                works[folder] = Self(
                    repository: origin.repository,
                    folder: Git.Path(rawValue: Swift.String(folder.dropFirst(origin.root.count + 1))),
                    dependencies: known?.dependencies ?? dependencies(in: folder),
                    targets: (known?.targets ?? []) + [place.target].compactMap(\.self),
                    kinds: (known?.kinds ?? []) + [place.kind].compactMap(\.self)
                )
            }
            return folders.compactMap { works[$0] }
        }

        private static func origin(of path: Swift.String) -> Rule.Delivery.Origin? {
            guard let root = Rule.Shell.ancestor(of: path, holding: ".git"), let place = Path(checking: root),
                let repository = Git.Client().origin(containing: place).flatMap(Rule.Delivery.owned)
            else { return nil }
            return .init(repository: repository, root: root)
        }

        private static func folder(of path: Swift.String, under root: Swift.String) -> Swift.String {
            let inside = path.dropFirst(root.count).split(separator: "/")
            let above = inside.firstIndex(where: Place.holds).map { "/" + (inside[..<$0] + ["-"]).joined(separator: "/") }
            guard let folder = Rule.Shell.ancestor(of: above.map { root + $0 } ?? path, holding: "Package.swift"),
                folder == root || folder.hasPrefix(root + "/")
            else { return root }
            return folder
        }

        private static func dependencies(in folder: Swift.String) -> [Swift.String] {
            guard let manifest = Rule.Shell.Disk.bytes(folder + "/Package.swift") else { return [] }
            let stated: [Package.Dependency.Declaration]
            do throws(Package.Dependency.Declaration.Parser.Error) {
                stated = try Package.Dependency.Declaration.Parser().parse(manifest)
            } catch {
                return []
            }
            return stated.compactMap { declaration in
                let place: Swift.String? =
                    switch declaration {
                    case .url(let url, _): url
                    case .path(let path, _): path
                    case .registry, .malformed: nil
                    }
                return place.map { place in
                    let name = Rule.Shell.name(of: place)
                    return (name.hasSuffix(".git") ? Swift.String(name.dropLast(4)) : name).lowercased()
                }
            }
        }

        var name: Swift.String {
            targets.isEmpty ? repository.description : "\(repository) (\(targets.joined(separator: ", ")))"
        }
    }
#endif
