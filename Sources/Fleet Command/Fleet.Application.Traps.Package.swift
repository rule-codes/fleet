#if Command
    import File_System
    import Fleet

    extension Fleet.Application.Traps {
        struct Package {
            let root: Swift.String
        }
    }

    extension Fleet.Application.Traps.Package {
        init?(holding file: Swift.String, among sources: Swift.Set<Swift.String> = []) throws(Fleet::Fleet.Error) {
            var folder = file[...]
            while let slash = folder.lastIndex(of: "/") {
                folder = folder[..<slash]
                let manifest = "\(folder)/Package.swift"
                if !sources.contains(manifest), File.System.Stat.exists(at: try Fleet.Application.Compose.path(manifest)) {
                    self.init(root: Swift.String(folder))
                    return
                }
            }
            return nil
        }

        var name: Swift.String { root.split(separator: "/").last.map(Swift.String.init(_:)) ?? root }
    }
#endif
