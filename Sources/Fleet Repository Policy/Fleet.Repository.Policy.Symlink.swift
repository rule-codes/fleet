#if Command
    import File_System
    import Git
    public import Fleet

    extension Fleet.Repository.Policy {
        public enum Symlink {}
    }

    extension Fleet.Repository.Policy.Symlink {
        public static func findings(at root: Swift.String) throws(Error) -> [Finding] {
            let top: File.Directory
            do { top = try File.Directory(validating: root) } catch { throw .unreadableRoot(root) }
            var findings: [Finding] = []
            var pending = try Self.names(at: top, orElse: .unreadableRoot(root))
            while let path = pending.popLast() {
                let absolute = root + "/" + path
                let filePath: File.Path
                let gitPath: Git.Path
                do {
                    filePath = try File.Path(absolute)
                    gitPath = try Git.Path(path)
                } catch {
                    throw .unreadablePath(path)
                }
                let stat = File(filePath).stat
                guard stat.isSymlink else {
                    if stat.isDirectory {
                        let children = try Self.names(at: File.Directory(filePath), orElse: .unreadablePath(path))
                        pending.append(contentsOf: children.map { path + "/" + $0 })
                    }
                    continue
                }
                if !stat.exists { findings.append(.init(path: gitPath)) }
            }
            return findings.sorted { $0.path < $1.path }
        }

        private static func names(at directory: File.Directory, orElse error: Error) throws(Error) -> [Swift.String] {
            guard let names = Fleet.Repository.Policy.names(at: directory) else { throw error }
            return names
        }
    }
#endif
