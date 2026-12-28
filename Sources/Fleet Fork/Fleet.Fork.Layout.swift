#if Command
    package import File_System
    package import Git
    internal import Package_Manager_Model
    package import Fleet
    internal import Fleet_Composition

    extension Fleet.Fork {
        package struct Layout: Swift.Hashable {
            package var targets: [Fleet.Fork.Layout.Target]
        }
    }

    extension Fleet.Fork.Layout {
        package init(of checkout: File.Directory) throws(Fleet::Fleet.Error) {
            self.init(of: try Fleet::Fleet.Composition.Member(checkout: checkout).manifest.targets, at: checkout)
        }

        init(of targets: [Package.Manifest.Target], at checkout: File.Directory) {
            self.init(
                targets: targets.map { target in
                    var folder = Self.path(Fleet::Fleet.Composition.Member.folder(of: target, at: checkout))
                    if target.path == nil, folder.map({ Self.isDirectory($0, in: checkout) }) != true {
                        let roots = Fleet::Fleet.Composition.Member.roots.compactMap { Self.path($0) }
                        folder = roots.first { Self.isDirectory($0, in: checkout) } ?? folder
                    }
                    return .init(folder: folder, manifest: target)
                }
            )
        }

        private static func isDirectory(_ folder: Git.Path, in checkout: File.Directory) -> Swift.Bool {
            let stated = "\(checkout.path)/\(folder)"
            do throws(File.Path.Error) {
                return File(try File.Path(stated)).stat.isDirectory
            } catch {
                return false
            }
        }

        static func path(_ stated: some Swift.StringProtocol) -> Git.Path? {
            Git.Path(rawValue: stated.split(separator: "/").filter { $0 != "." }.joined(separator: "/"))
        }
    }

    extension Fleet.Fork.Layout {
        package var folders: [Swift.String: Swift.String] {
            Swift.Dictionary(targets.filter(\.isRead).map { ($0.folder?.description ?? "", "\($0.manifest.name)") }) { first, _ in first }
        }

        package func reads(_ path: Git.Path) -> Swift.Bool {
            guard !path.components.contains(where: { $0.first == "." }),
                path.components.count > 1 || !path.description.hasPrefix("Package")
            else { return false }
            let holding = targets.filter { target in target.folder.map(path.isWithin) ?? true }
            guard let target = holding.max(by: { $0.depth < $1.depth }), target.isRead else { return false }
            let inner = Self.path(path.components.dropFirst(target.depth).joined(separator: "/"))
            func covers(_ stated: Swift.String) -> Swift.Bool {
                guard let folder = Self.path(stated) else { return true }
                return inner.map { $0 == folder || $0.isWithin(folder) } ?? false
            }
            guard !target.manifest.exclude.contains(where: covers) else { return false }
            return target.manifest.sources.map { $0.contains(where: covers) } ?? true
        }
    }
#endif
