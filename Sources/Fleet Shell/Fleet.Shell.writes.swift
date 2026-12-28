#if Command && !os(Windows)
    import File_System
    import Git
    import Git_Command
    import ISO_9945_Utility_Write
    import Path
    package import Fleet

    extension Fleet.Shell {
        package func writes(of run: Run) -> [Fleet.Shell.Write] {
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
            return table.writes(of: [.init(folder: run.folder.path, command: command)], home: home) { Disk.isFolder($0) }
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
                    word.hasPrefix("-") ? nil : script(word, in: run.folder).map { (word: word, text: $0) }
                }
                if !patches.isEmpty {
                    words.removeAll { word in patches.contains { $0.word == word } }
                    input = patches.map(\.text).joined(separator: "\n")
                }
            }
            return [Git.Command(words: words, input: input)].compactMap(\.self).flatMap { effects(of: $0, in: run.folder) }
        }

        private func patched(_ run: Run) -> [Write] {
            var strip: Swift.String?
            var below: Swift.String?
            var text = run.input
            var rest = run.arguments[...]
            while let word = rest.popFirst() {
                if word == "-d" || word == "--directory" {
                    below = rest.popFirst() ?? below
                } else if word == "-p" {
                    strip = rest.popFirst()
                } else if word.hasPrefix("-p") {
                    strip = Swift.String(word.dropFirst(2))
                } else if word == "-i" || word == "--input" {
                    text = rest.popFirst().flatMap { script($0, in: run.folder) }
                } else if !word.hasPrefix("-") {
                    text = script(word, in: run.folder) ?? text
                }
            }
            guard let text else { return [] }
            let strips = strip ?? (text.contains("+++ b/") ? "1" : "0")
            return [Git.Command(words: ["git", "apply", "-p", strips], input: text)].compactMap(\.self).flatMap { effects(of: $0, below: below, in: run.folder) }
        }

        private func effects(of command: Git.Command, below: Swift.String? = nil, in folder: File.Directory) -> [Write] {
            let directories = [below].compactMap(\.self) + command.directories.map(\.description)
            func write(_ path: Git.Pathspec, _ manner: Write.Manner) -> Write {
                Write(path, below: directories, manner: manner, of: self, in: folder)
            }
            return command.effects.flatMap { effect -> [Write] in
                switch effect {
                case .writes(let path): [write(path, .patched)]
                case .removes(let path): [write(path, .removed)]
                case .restores(let paths, from: .revision(let revision)): paths.map { write($0, .restored(from: revision)) }
                case .forces(let paths): paths.map { write($0, .forced) }
                case .restores, .tree, .patch, .shows: []
                }
            }
        }

        private func scripted(_ run: Run) -> [Write] {
            guard let script = Script(run, home: home) else { return [] }
            let found = script.writes()
            let certain = found.paths.map { Write(path: absolute($0, in: run.folder), manner: .changed) }
            guard found.isOpen else { return certain }
            return certain
                + found.guesses.compactMap { guess in
                    let places = found.folders.compactMap { directory(absolute($0, in: run.folder), in: run.folder) }
                        .map { absolute(guess, in: $0) }
                    return
                        (places.first { Disk.holds(File.Path(checking: $0)) }
                        ?? places.first { Disk.isFolder(File.Path(checking: Self.folder(of: $0))) })
                        .map { Write(path: $0, manner: .guessed) }
                }
        }
    }
#endif
