#if Command && !os(Windows)
    import ISO_9945_Utility_Write
    import Path
    package import Rule

    extension Rule.Shell {
        static let depth = 2

        package func runs(_ command: Swift.String, in folder: Swift.String) -> [Rule.Shell.Run] {
            runs(command, in: folder, input: nil, depth: 0)
        }

        private func runs(_ text: Swift.String, in folder: Swift.String, input: Swift.String?, depth: Swift.Int) -> [Run] {
            ISO.`9945`.ShellCommandLanguage.Program(reading: text, options: .bash)
                .expansions(folder: Path(checking: folder) ?? ".", home: home)
                .flatMap { runs($0, input: input, depth: depth) }
        }

        private func runs(
            _ expansion: ISO.`9945`.ShellCommandLanguage.Expansion,
            input: Swift.String?,
            depth: Swift.Int
        ) -> [Run] {
            let outer = self.input(of: expansion) ?? input
            return table.commands(running: expansion, home: home).flatMap { inner in
                let run = Run(folder: inner.folder.description, command: Self.named(inner.command), input: self.input(of: inner) ?? outer)
                return [run] + fed(run, depth: depth)
            }
        }

        private func fed(_ run: Run, depth: Swift.Int) -> [Run] {
            guard ["sh", "bash", "zsh", "dash"].contains(run.tool), depth < Self.depth else { return [] }
            var words = run.command.words.dropFirst()
            while let option = words.first?.text, option.hasPrefix("-") {
                words = words.dropFirst()
                if !option.hasPrefix("--"), option.contains("c") { return [] }
                if ["-o", "-O"].contains(option) { words = words.dropFirst() }
            }
            guard let script = words.first?.text else {
                return run.input.map { runs($0, in: run.folder, input: nil, depth: depth + 1) } ?? []
            }
            if table.rules[Self.name(of: script)] != nil {
                return runs(.init(folder: Path(checking: run.folder) ?? ".", command: .init(words: Swift.Array(words))), input: run.input, depth: depth + 1)
            }
            guard following == .files, let text = Disk.script(absolute(script, in: run.folder)) else { return [] }
            return runs(text, in: run.folder, input: run.input, depth: depth + 1)
        }

        private static func named(
            _ command: ISO.`9945`.ShellCommandLanguage.Command.Simple
        ) -> ISO.`9945`.ShellCommandLanguage.Command.Simple {
            guard command.words.count > 1, name(of: command.words[0].text) == "swift", command.words[1].text == "format" else { return command }
            return .init(
                assignments: command.assignments,
                words: [.init(literal: "swift-format")] + command.words.dropFirst(2),
                redirections: command.redirections
            )
        }

        private func input(of expansion: ISO.`9945`.ShellCommandLanguage.Expansion) -> Swift.String? {
            for redirection in expansion.command.redirections.reversed() where (redirection.descriptor ?? 0) == 0 {
                switch redirection.operator {
                case .hereDocument, .hereDocumentStrippingTabs: return redirection.hereDocument?.body
                case .hereString: return redirection.target.text
                case .input: return Disk.script(absolute(redirection.target.text, in: expansion.folder.description))
                default: continue
                }
            }
            return nil
        }
    }
#endif
