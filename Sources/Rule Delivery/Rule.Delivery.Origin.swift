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
            guard let command = Git.Command(words: ["git"] + words) else { return nil }
            let folder = command.directories.reduce(folder) { shell.absolute($1.description, in: $0) }
            if let clone = words.firstIndex(of: "clone") {
                self.init(clone: words[(clone + 1)...], in: folder, shell: shell)
            } else if let remote = words.firstIndex(of: "remote"), words.dropFirst(remote + 1).first == "add",
                let repository = words.last.flatMap(Rule.Delivery.owned)
            {
                self.init(repository: repository, root: folder)
            } else {
                return nil
            }
        }

        private init?(clone words: Swift.ArraySlice<Swift.String>, in folder: Swift.String, shell: Rule.Shell) {
            guard let place = words.firstIndex(where: { Rule.Delivery.owned($0) != nil }), let repository = Rule.Delivery.owned(words[place]) else {
                return nil
            }
            let stated = words[(place + 1)...].first { !$0.hasPrefix("-") }
            self.init(repository: repository, root: shell.absolute(stated ?? Rule.Shell.name(of: repository.description), in: folder))
        }
    }
#endif
