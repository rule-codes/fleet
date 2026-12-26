#if Command && !os(Windows)
    import Git
    import Git_Command
    import ISO_9945_Utility_Write
    package import Rule

    extension Rule.Shell {
        package func writes(of run: Run) -> [Rule.Shell.Write] {
            var writes = stated(run)
            switch run.tool {
            case "git": writes += versioned(run)
            case "patch": writes += patched(run)
            default: writes += scripted(run)
            }
            var seen: Swift.Set<Write> = []
            return writes.filter { seen.insert($0).inserted }
        }

        private func stated(_ run: Run) -> [Write] {
            var words = run.command.words
            if let rule = table.rules[run.tool], case .operands = rule.effect {} else { words = [] }
            let command = ISO.`9945`.ShellCommandLanguage.Command.Simple(words: words, redirections: run.command.redirections)
            return table.writes(of: [.init(folder: run.folder, command: command)], home: home) { Disk.isFolder($0.description) }
                .map { write in
                    let path = write.path.description
                    guard write.manner != .removed else { return Write(path: path, manner: .removed) }
                    let isPlaced = ["cp", "mv", "ln", "install"].contains(run.tool) && run.words.last.map(Self.name) != Self.name(of: path)
                    return Write(path: path, manner: isPlaced ? .placed : .changed)
                }
        }

        private func versioned(_ run: Run) -> [Write] {
            var words = ["git"] + run.arguments
            var input = run.input
            if words.contains("apply") || words.contains("am") {
                let patches = words.dropFirst().compactMap { word in
                    word.hasPrefix("-") ? nil : Disk.script(absolute(word, in: run.folder)).map { (word: word, text: $0) }
                }
                if !patches.isEmpty {
                    words.removeAll { word in patches.contains { $0.word == word } }
                    input = patches.map(\.text).joined(separator: "\n")
                }
            }
            return Git.Command(words: words, input: input).map { effects(of: $0, in: run.folder) } ?? []
        }

        private func patched(_ run: Run) -> [Write] {
            var strip: Swift.String?
            var folder = run.folder
            var text = run.input
            var rest = run.arguments[...]
            while let word = rest.popFirst() {
                if word == "-d" || word == "--directory" {
                    folder = rest.popFirst().map { absolute($0, in: run.folder) } ?? folder
                } else if word == "-p" {
                    strip = rest.popFirst()
                } else if word.hasPrefix("-p") {
                    strip = Swift.String(word.dropFirst(2))
                } else if word == "-i" || word == "--input" {
                    text = rest.popFirst().flatMap { Disk.script(absolute($0, in: run.folder)) }
                } else if !word.hasPrefix("-") {
                    text = Disk.script(absolute(word, in: run.folder)) ?? text
                }
            }
            guard let text else { return [] }
            let strips = strip ?? (text.contains("+++ b/") ? "1" : "0")
            return Git.Command(words: ["git", "apply", "-p", strips], input: text).map { effects(of: $0, in: folder) } ?? []
        }

        private func effects(of command: Git.Command, in folder: Swift.String) -> [Write] {
            let folder = command.directories.reduce(folder) { absolute($1.description, in: $0) }
            func path(_ stated: Git.Pathspec) -> Swift.String { absolute(stated.rawValue, in: folder) }
            return command.effects.flatMap { effect -> [Write] in
                switch effect {
                case .writes(let path): [Write(path: absolute(path.rawValue, in: folder), manner: .patched)]
                case .removes(let path): [Write(path: absolute(path.rawValue, in: folder), manner: .removed)]
                case .restores(let paths, from: .revision(let revision)): paths.map { Write(path: path($0), manner: .restored(from: revision)) }
                case .forces(let paths): paths.map { Write(path: path($0), manner: .forced) }
                case .restores, .tree, .patch, .shows: []
                }
            }
        }

        private func scripted(_ run: Run) -> [Write] {
            guard let script = Script(run, home: home) else { return [] }
            let found = script.writes()
            let certain = found.paths.map { Write(path: absolute($0, in: run.folder), manner: .changed) }
            guard found.isOpen else { return certain }
            return certain + found.guesses.compactMap { guess in
                let places = found.folders.map { absolute(guess, in: absolute($0, in: run.folder)) }
                return (places.first(where: Disk.holds) ?? places.first { Disk.isFolder(Self.folder(of: $0)) })
                    .map { Write(path: $0, manner: .guessed) }
            }
        }
    }
#endif
