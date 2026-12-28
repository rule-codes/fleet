#if Command && !os(Windows)
    import File_System
    import Fleet
    import Fleet_Shell

    extension Fleet.Guard {
        func denied(command: Swift.String, in folder: File.Directory) -> Swift.String? {
            shell.runs(command, in: folder).lazy.compactMap(Self.denied).first
        }

        private static func denied(_ run: Fleet.Shell.Run) -> Swift.String? {
            let words = run.arguments
            switch run.tool {
            case "sudo": return "sudo"
            case "git-filter-repo": return "git filter-repo"
            case "gh": return words.starts(with: ["auth", "token"]) ? "gh auth token" : nil
            case "heroku": return words.first.flatMap { ["config:get", "auth:token"].contains($0) ? "heroku " + $0 : nil }

            case "rm":
                let options = words.filter { $0.hasPrefix("-") }
                let letters = options.filter { !$0.hasPrefix("--") }.joined().lowercased()
                let isRecursive = letters.contains("r") || options.contains("--recursive")
                let isForced = letters.contains("f") || options.contains("--force")
                guard isRecursive, isForced else { return nil }
                return words.first { word in ["/", "~", "$HOME", "${HOME}"].contains(where: word.hasPrefix) }.map { "rm -rf " + $0 }

            case "git":
                var rest = words[...]
                while let option = rest.first, option.hasPrefix("-") {
                    rest = rest.dropFirst(["-C", "-c", "--git-dir", "--work-tree", "--namespace"].contains(option) ? 2 : 1)
                }
                if rest.first == "filter-repo" { return "git filter-repo" }
                guard rest.first == "push", rest.contains(where: Self.isForce) else { return nil }
                return "git push --force"

            default: return nil
            }
        }

        private static func isForce(_ word: Swift.String) -> Swift.Bool {
            if word.hasPrefix("--") { return word == "--force" || word.hasPrefix("--force-with-lease") }
            return word.hasPrefix("-") && word.contains("f")
        }
    }
#endif
