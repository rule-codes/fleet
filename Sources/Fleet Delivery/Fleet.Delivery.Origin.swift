#if Command && !os(Windows)
    package import File_System
    import Git
    import Git_Command
    import Path
    package import Fleet
    import Fleet_Shell

    extension Fleet.Delivery {
        package struct Origin: Swift.Hashable {
            package let repository: Fleet.Repository.Slug
            package let root: File.Directory
        }
    }

    extension Fleet.Delivery.Origin {
        init?(_ run: Fleet.Shell.Run, shell: Fleet.Shell) {
            let words = run.arguments
            switch run.tool {
            case "git": self.init(git: words, in: run.folder, shell: shell)

            case "gh" where words.starts(with: ["repo", "clone"]):
                self.init(clone: words.dropFirst(2).prefix { $0 != "--" }, in: run.folder, shell: shell)

            default: return nil
            }
        }

        private init?(git words: [Swift.String], in folder: File.Directory, shell: Fleet.Shell) {
            let command = [Git.Command(words: ["git"] + words)].compactMap(\.self)
            let entered = command.flatMap(\.directories).reduce(folder as File.Directory?) { folder, next in
                folder.flatMap { shell.directory(next.description, in: $0) }
            }
            guard let folder = entered else { return nil }
            let clone = words.drop { $0 != "clone" }
            if !clone.isEmpty {
                self.init(clone: clone.dropFirst(), in: folder, shell: shell)
            } else if words.drop(while: { $0 != "remote" }).starts(with: ["remote", "add"]),
                let repository = words.last.flatMap(Fleet.Delivery.owned)
            {
                self.init(repository: repository, root: folder)
            } else {
                return nil
            }
        }

        private init?(clone words: Swift.ArraySlice<Swift.String>, in folder: File.Directory, shell: Fleet.Shell) {
            let words = words.drop { Fleet.Delivery.owned($0) == nil }
            guard let repository = words.first.flatMap(Fleet.Delivery.owned) else { return nil }
            let stated = words.dropFirst().first { !$0.hasPrefix("-") }
            guard let root = shell.directory(stated ?? Fleet.Shell.name(of: repository.description), in: folder) else { return nil }
            self.init(repository: repository, root: root)
        }
    }
#endif
