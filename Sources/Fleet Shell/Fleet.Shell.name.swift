#if Command && !os(Windows)
    package import File_System
    import Path
    internal import Fleet

    extension Fleet.Shell {
        // swift-linter:disable:next raw concept
        // REASON: a word of a command, which may be empty or no valid path and is judged all the same
        package func absolute(_ path: Swift.String, in folder: File.Directory) -> Swift.String {
            let isHome = Self.isHome(path)
            let joined = isHome ? home + path.dropFirst() : Self.isRooted(path) ? path : folder.description + "/" + path
            return Path(checking: joined)?.normalized.description ?? joined
        }

        package func directory(_ word: Swift.String, in folder: File.Directory) -> File.Directory? {
            File.Path(checking: absolute(word, in: folder)).map(File.Directory.init)
        }

        // swift-linter:disable:next raw concept
        // REASON: the word judged may be no valid path, and its last component is judged all the same
        package static func name(of path: Swift.String) -> Swift.String {
            path.split(separator: "/").last.map(Swift.String.init) ?? path
        }

        // swift-linter:disable:next raw concept
        // REASON: the word judged may be empty or no valid path, and folders above it may still be there
        package static func folder(of path: Swift.String) -> Swift.String {
            guard let slash = path.lastIndex(of: "/") else { return "." }
            return slash == path.startIndex ? "/" : Swift.String(path[..<slash])
        }

        // swift-linter:disable:next raw concept
        // REASON: the word judged may be no valid path while a folder above it holds the name
        package static func ancestor(of path: Swift.String, holding name: Swift.String) -> Swift.String? {
            var folder = Self.folder(of: path)
            while folder.hasPrefix("/"), folder != "/" {
                if Disk.holds(File.Path(checking: folder + "/" + name)) { return folder }
                folder = Self.folder(of: folder)
            }
            return nil
        }

        static func isHome(_ word: Swift.String) -> Swift.Bool { word == "~" || word.hasPrefix("~/") }

        static func isRooted(_ word: Swift.String) -> Swift.Bool { isHome(word) || word.hasPrefix("/") }
    }
#endif
