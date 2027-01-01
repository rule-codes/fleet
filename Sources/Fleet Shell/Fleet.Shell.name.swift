#if Command && !os(Windows)
    public import File_System
    import Path
    public import Fleet

    extension Fleet.Shell {
        public func absolute(_ path: Fleet.Word, in folder: File.Directory) -> Fleet.Word {
            let isHome = Self.isHome(path.text)
            let joined = isHome ? home + path.text.dropFirst() : Self.isRooted(path.text) ? path.text : folder.description + "/" + path.text
            return Fleet.Word(Path(checking: joined)?.normalized.description ?? joined)
        }

        public func directory(_ word: Swift.String, in folder: File.Directory) -> File.Directory? {
            File.Path(checking: absolute(.init(word), in: folder).text).map(File.Directory.init)
        }

        public static func name(of path: Fleet.Word) -> Fleet.Word {
            path.text.split(separator: "/").last.map { Fleet.Word($0) } ?? path
        }

        public static func folder(of path: Fleet.Word) -> Fleet.Word {
            guard let slash = path.text.lastIndex(of: "/") else { return "." }
            return slash == path.text.startIndex ? "/" : Fleet.Word(path.text[..<slash])
        }

        public static func ancestor(of path: Fleet.Word, holding name: Fleet.Word) -> Fleet.Word? {
            var folder = Self.folder(of: path)
            while folder.text.hasPrefix("/"), folder != "/" {
                if Disk.holds(File.Path(checking: folder.text + "/" + name.text)) { return folder }
                folder = Self.folder(of: folder)
            }
            return nil
        }

        static func isHome(_ word: Swift.String) -> Swift.Bool { word == "~" || word.hasPrefix("~/") }

        static func isRooted(_ word: Swift.String) -> Swift.Bool { isHome(word) || word.hasPrefix("/") }
    }
#endif
