#if Command && !os(Windows)
    import Path
    internal import Rule

    extension Rule.Shell {
        package func absolute(_ path: Swift.String, in folder: Swift.String) -> Swift.String {
            let isHome = path == "~" || path.hasPrefix("~/")
            let joined = isHome ? home + path.dropFirst() : path.hasPrefix("/") ? path : folder + "/" + path
            return Path(checking: joined)?.normalized.description ?? joined
        }

        package static func name(of path: Swift.String) -> Swift.String {
            path.split(separator: "/").last.map(Swift.String.init) ?? path
        }

        package static func folder(of path: Swift.String) -> Swift.String {
            guard let slash = path.lastIndex(of: "/") else { return "." }
            return slash == path.startIndex ? "/" : Swift.String(path[..<slash])
        }

        package static func ancestor(of path: Swift.String, holding name: Swift.String) -> Swift.String? {
            var folder = Self.folder(of: path)
            while folder.hasPrefix("/"), folder != "/" {
                if Disk.holds(folder + "/" + name) { return folder }
                folder = Self.folder(of: folder)
            }
            return nil
        }
    }
#endif
