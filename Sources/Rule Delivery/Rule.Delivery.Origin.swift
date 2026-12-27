#if Command && !os(Windows)
    import Git
    import Git_Command
    import Path
    package import Rule
    import Rule_Shell

    extension Rule.Delivery {
        package struct Origin: Swift.Hashable {
            package let repository: Rule.Repository.Slug
            package let root: Swift.String
        }
    }

    extension Rule.Delivery.Origin {
        init?(_ run: Rule.Shell.Run, shell: Rule.Shell) {
            let words = run.arguments
            switch run.tool {
            case "git": self.init(git: words, in: run.folder, shell: shell)

            case "gh" where words.starts(with: ["repo", "clone"]):
                self.init(clone: words.dropFirst(2).prefix { $0 != "--" }, in: run.folder, shell: shell)

            default: return nil
            }
        }

        private init?(git words: [Swift.String], in folder: Swift.String, shell: Rule.Shell) {
            let command = [Git.Command(words: ["git"] + words)].compactMap(\.self)
            let folder = command.flatMap(\.directories).reduce(folder) { shell.absolute($1.description, in: $0) }
            let clone = words.drop { $0 != "clone" }
            if !clone.isEmpty {
                self.init(clone: clone.dropFirst(), in: folder, shell: shell)
            } else if words.drop(while: { $0 != "remote" }).starts(with: ["remote", "add"]),
                let repository = words.last.flatMap(Rule.Delivery.owned)
            {
                self.init(repository: repository, root: folder)
            } else {
                return nil
            }
        }

        private init?(clone words: Swift.ArraySlice<Swift.String>, in folder: Swift.String, shell: Rule.Shell) {
            let words = words.drop { Rule.Delivery.owned($0) == nil }
            guard let repository = words.first.flatMap(Rule.Delivery.owned) else { return nil }
            let stated = words.dropFirst().first { !$0.hasPrefix("-") }
            self.init(repository: repository, root: shell.absolute(stated ?? Rule.Shell.name(of: repository.description), in: folder))
        }
    }
#endif
