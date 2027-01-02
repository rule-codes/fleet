#if Command && !os(Windows)
    import File_System
    import Git
    import Git_Command
    import ISO_9945_Utility_Write
    import Path
    import Script
    public import Fleet

    extension Fleet.Shell {
        public func writes(of run: Run) -> [Fleet.Shell.Write] {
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
            if run.tool != "patch", let rule = table.rules[run.tool], case .operands = rule.effect {} else { words = [] }
            let command = ISO.`9945`.ShellCommandLanguage.Command.Simple(words: words, redirections: run.command.redirections)
            return tabled(command, in: run.folder)
                .map { write in
                    let path = Fleet.Word(write.path.description)
                    guard write.manner != .removed else { return Write(path: path, manner: .removed) }
                    let isPlaced = ["cp", "mv", "ln", "install"].contains(run.tool) && run.words.last.map { Self.name(of: .init($0)) } != Self.name(of: path)
                    return Write(path: path, manner: isPlaced ? .placed : .changed)
                }
        }

        private func tabled(
            _ command: ISO.`9945`.ShellCommandLanguage.Command.Simple,
            in folder: File.Directory,
            input: Swift.String? = nil
        ) -> [ISO.`9945`.Utility.Write] {
            table.writes(
                of: [.init(folder: folder.path, command: command)],
                home: home,
                input: input,
                reading: { Disk.script($0) },
                isFolder: { Disk.isFolder($0) }
            )
        }

        private func versioned(_ run: Run) -> [Write] {
            Git.Command(words: ["git"] + run.arguments, input: run.input) { script($0.description, in: run.folder) }
                .map { effects(of: $0, in: run.folder) } ?? []
        }

        private func patched(_ run: Run) -> [Write] {
            var words = Swift.Array(run.command.words.prefix(1))
            var input = run.input
            var rest = run.command.words.dropFirst()
            while let word = rest.popFirst() {
                if !word.text.hasPrefix("-") {
                    input = script(word.text, in: run.folder) ?? input
                } else {
                    words.append(word)
                    if table.rules[run.tool]?.values.contains(word.text) == true, let value = rest.popFirst() { words.append(value) }
                }
            }
            return tabled(.init(words: words), in: run.folder, input: input)
                .map { Write(path: .init($0.path.description), manner: $0.manner == .removed ? .removed : .patched) }
        }

        private func effects(of command: Git.Command, in folder: File.Directory) -> [Write] {
            func write(_ path: Git.Pathspec, _ manner: Write.Manner) -> Write {
                Write(command.resolved(path), manner: manner, of: self, in: folder)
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
            let script = Script(
                tool: run.tool,
                arguments: run.arguments,
                input: run.input,
                folder: run.folder,
                home: home,
                reading: { self.script($0, in: run.folder) }
            )
            guard let found = script?.writes(guessing: ".swift", isFolder: { Disk.isFolder(File.Path(checking: $0)) }) else { return [] }
            let certain = found.paths.map { Write(path: absolute(.init($0), in: run.folder), manner: .changed) }
            guard found.isOpen else { return certain }
            return certain
                + found.guesses.compactMap { guess in
                    let places = found.folders.compactMap { directory(absolute(.init($0), in: run.folder).text, in: run.folder) }
                        .map { absolute(.init(guess), in: $0) }
                    return
                        (places.first { Disk.holds(File.Path(checking: $0.text)) }
                        ?? places.first { Disk.isFolder(File.Path(checking: Self.folder(of: $0).text)) })
                        .map { Write(path: $0, manner: .guessed) }
                }
        }
    }
#endif
