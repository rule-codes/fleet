#if Command
    package import File_System
    package import Git
    package import Git_Client
    package import Fleet
    import Fleet_Checkout

    extension Fleet.Application.Context {
        package struct Place: Sendable, Equatable {
            package let repository: Fleet::Fleet.Repository.Slug
            package let top: File.Path
            package let folder: Swift.String?
            package let manifests: Swift.Set<Swift.String>
            package let paths: [Swift.String]
        }
    }

    extension Fleet.Application.Context.Place {
        package init(at given: File.Path, paths stated: [Swift.String] = [], git: Git.Client = .init()) throws(Fleet::Fleet.Error) {
            let current = try Self.canonical(given)
            let remote: Swift.String
            let root: Swift.String
            let listed: [Swift.String]
            do throws(Git.Client.Error) {
                root = try git.top(at: current)
                remote = try git.remote("origin", at: current)
                listed = try git.paths(at: File.Path(stringLiteral: root))
            } catch {
                throw .repository("cannot read the Git checkout at \(current): \(error)")
            }
            let top = try Self.canonical(try Fleet.Application.Compose.path(root))
            let manifests = Swift.Set(
                listed.filter { $0 == "Package.swift" || $0.hasSuffix("/Package.swift") }
                    .filter { path in File.Path(checking: path).map { File(top / $0).stat.isFile } == true }
                    .map(Self.folder(of:))
            )
            var paths: [Swift.String] = []
            for path in stated { paths.append(try Self.local(path, from: current, top: top)) }
            self.repository = try Fleet::Fleet.Repository.origin(remote)
            self.top = top
            self.manifests = manifests
            self.paths = paths
            guard let first = paths.first else {
                self.folder = Self.local(current, in: top).flatMap { Self.nearest($0, among: manifests) }
                return
            }
            let folder = Self.package(of: first, among: manifests)
            self.folder = folder
            for path in paths {
                let other = Self.package(of: path, among: manifests)
                guard other == folder else {
                    throw .configuration("\(path) is in \(Self.named(other)) and \(first) in \(Self.named(folder)); ask once for each package")
                }
            }
        }
    }

    extension Fleet.Application.Context.Place {
        package var root: File.Path {
            folder.flatMap { File.Path(checking: $0) }.map { top / $0 } ?? top
        }

        package var packages: [Swift.String] {
            manifests.filter { !$0.split(separator: "/").contains(where: Fleet::Fleet.Checkout.Place.holds) }.sorted().map { $0.isEmpty ? "." : $0 }
        }

        package func inside(_ path: Swift.String) -> Swift.String {
            guard let folder, !folder.isEmpty else { return path }
            return Swift.String(path.dropFirst(folder.count + 1))
        }

        package func package(changed path: Swift.String) -> Swift.String? {
            let prefix = folder.map { $0.isEmpty ? "" : $0 + "/" } ?? ""
            let nested = manifests.compactMap { manifest -> Swift.String? in
                if manifest == folder { return "" }
                return manifest.hasPrefix(prefix) ? Swift.String(manifest.dropFirst(prefix.count)) : nil
            }
            return Self.package(of: path, among: Swift.Set(nested)).flatMap { $0.isEmpty ? folder : prefix + $0 }
        }

        package static func named(_ folder: Swift.String?) -> Swift.String {
            switch folder {
            case nil: "no package"
            case "": "the package at the top of the checkout"
            case let folder?: "the package in the folder \(folder)"
            }
        }

        static func package(of path: Swift.String, among manifests: Swift.Set<Swift.String>) -> Swift.String? {
            let above = path.split(separator: "/").dropLast().prefix { !Fleet::Fleet.Checkout.Place.holds($0) }
            return nearest(above.joined(separator: "/"), among: manifests)
        }

        static func nearest(_ folder: Swift.String, among manifests: Swift.Set<Swift.String>) -> Swift.String? {
            var folder = folder
            while !manifests.contains(folder) {
                guard !folder.isEmpty else { return nil }
                folder = Self.folder(of: folder)
            }
            return folder
        }

        private static func folder(of path: Swift.String) -> Swift.String {
            path.split(separator: "/").dropLast().joined(separator: "/")
        }
    }

    extension Fleet.Application.Context.Place {
        private static func local(_ stated: Swift.String, from current: File.Path, top: File.Path) throws(Fleet::Fleet.Error) -> Swift.String {
            let path = try Fleet.Application.Compose.path(stated)
            let whole = (path.isAbsolute ? path : current / path).normalized
            var present = whole
            while !File.System.Stat.exists(at: present), let above = File(present).parent?.path { present = above }
            let real = try canonical(present)
            let resolved = whole.route(from: present).map { $0 == "." ? real : real / $0 }
            guard let resolved, let local = local(resolved, in: top) else {
                throw .configuration("\(stated) is not in the Git checkout at \(top)")
            }
            guard stated.hasSuffix("/") || File(resolved).stat.isDirectory else { return local }
            return local.isEmpty ? "-" : "\(local)/-"
        }

        private static func local(_ path: File.Path, in top: File.Path) -> Swift.String? {
            guard let route = path.route(from: top)?.portable, route != "..", !route.hasPrefix("../") else { return nil }
            return route == "." ? "" : route
        }

        private static func canonical(_ path: File.Path) throws(Fleet::Fleet.Error) -> File.Path {
            do throws(File.System.Canonical.Error) {
                return try File.System.Canonical.resolve(path)
            } catch {
                throw .filesystem("cannot resolve \(path): \(error)")
            }
        }
    }
#endif
