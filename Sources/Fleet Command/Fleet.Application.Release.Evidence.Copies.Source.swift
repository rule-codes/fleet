#if Command
    import Fleet

    extension Fleet.Application.Release.Evidence.Copies {
        struct Source: Swift.Sendable {
            let name: Swift.String
            let version: Swift.String
            let sha: Swift.String
            let files: [(path: Swift.String, lines: [Fleet.Application.Release.Evidence.Copies.Line])]
        }
    }

    extension Fleet.Application.Release.Evidence.Copies.Source {
        init(name: Swift.String, version: Swift.String, sha: Swift.String, under root: Swift.String) throws(Fleet::Fleet.Error) {
            let paths = try Fleet.Application.Allocations.files(under: root) { path in
                Fleet.Application.Release.Evidence.Copies.extensions.contains(where: path.hasSuffix) && !path.contains("/.build/") && !path.contains("/.git/")
            }
            let base = "\(try Fleet.Application.Compose.path(root))"
            var files: [(path: Swift.String, lines: [Fleet.Application.Release.Evidence.Copies.Line])] = []
            for path in paths {
                let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(path))
                let relative = Swift.String(path.dropFirst(base.count).drop { $0 == "/" })
                files.append((relative, Fleet.Application.Release.Evidence.Copies.lines(of: text)))
            }
            self.init(name: name, version: version, sha: sha, files: files)
        }
    }
#endif
