#if Command && !os(Windows)
    import Rule

    extension Rule.Shell.Script.Evaluator {
        private static let wholes: Swift.Set<Swift.String> = [
            "writeFile", "writeFileSync", "appendFile", "appendFileSync", "createWriteStream", "outputFile", "outputFileSync",
        ]
        private static let copies: Swift.Set<Swift.String> = [
            "copy", "copy2", "copyfile", "copyFile", "copyFileSync", "move", "rename", "renameSync", "renames", "replace", "cp", "cpSync", "mv", "install",
        ]
        private static let copiers: Swift.Set<Swift.String> = ["shutil", "os", "fs", "fsPromises", "fsp", "fs.promises", "FileUtils", "File"]
        private static let openers: Swift.Set<Swift.String> = ["io", "codecs", "File", "IO", "fs", "Kernel", "gzip", "fsPromises", "fsp", "fs.promises"]

        mutating func write(_ name: Swift.String, _ index: Swift.Int) {
            guard let range = arguments(after: index) else { return }
            let given = parts(range)
            let parts = given.filter { !isNamed($0) }
            let receiver = receiver(before: index)
            let module = receiver.flatMap(module)
            if Self.wholes.contains(name) {
                write(parts.first)
            } else if name == "write_text" || name == "write_bytes" {
                write(receiver)
            } else if name == "write" || name == "binwrite" {
                if ["File", "IO", "Bun"].contains(module) { write(parts.first) }
            } else if name == "open" || name == "openSync" {
                let isOpener = receiver == nil || module.map(Self.openers.contains) == true
                let mode = named("mode", in: given) ?? (isOpener ? parts.dropFirst().first : parts.first)
                if mode.flatMap({ value($0) })?.texts.contains(where: Self.isWriting) == true { write(isOpener ? parts.first : receiver) }
            } else if Self.copies.contains(name) {
                copy(name, parts, receiver: receiver, module: module)
            } else if name == "input", module == "fileinput", named("inplace", in: given) != nil {
                write(parts.first ?? named("files", in: given))
            }
        }

        private static func isWriting(_ mode: Swift.String) -> Swift.Bool {
            mode.utf8.count <= 4 && mode.contains { "wax+".contains($0) }
        }

        private mutating func write(_ range: Swift.Range<Swift.Int>?) {
            if let value = range.flatMap({ value($0) }) {
                result.paths += value.texts
            } else {
                result.isOpen = true
            }
        }

        private mutating func copy(
            _ name: Swift.String,
            _ parts: [Swift.Range<Swift.Int>],
            receiver: Swift.Range<Swift.Int>?,
            module: Swift.String?
        ) {
            let isBare = receiver == nil && (name.hasSuffix("Sync") || name.lowercased() == "copyfile")
            guard isBare || module.map(Self.copiers.contains) == true else {
                guard receiver != nil, name == "rename" || name == "replace", parts.count == 1 else { return }
                if name == "rename" || value(parts[0]) != nil { write(parts[0]) }
                return
            }
            guard parts.count > 1 else { return }
            guard let target = value(parts[1]) else {
                result.isOpen = true
                return
            }
            let sources = value(parts[0])?.texts ?? []
            for path in target.texts {
                let isFolder = path.hasSuffix("/") || Rule.Shell.Disk.isFolder(Rule.Shell.Script.Value.path(script.folder, path))
                result.paths += isFolder ? sources.map { Rule.Shell.Script.Value.path(path, Rule.Shell.name(of: $0)) } : [path]
            }
        }

        private func arguments(after index: Swift.Int) -> Swift.Range<Swift.Int>? {
            if token(index + 1) == .character("(") {
                guard let close = partners[index + 1], close > index else { return nil }
                return index + 2..<close
            }
            guard script.language == .ruby, token(index - 1) == .character("."), let next = token(index + 1), next != .line else { return nil }
            if case .symbol = next { return nil }
            return index + 1..<end(of: index + 1) { [.line, .character(";"), .name("do")].contains($0) }
        }

        private func isNamed(_ range: Swift.Range<Swift.Int>) -> Swift.Bool {
            guard range.count > 2, case .name = tokens[range.lowerBound] else { return false }
            return tokens[range.lowerBound + 1] == .character("=") && tokens[range.lowerBound + 2] != .character("=")
        }

        private func named(_ name: Swift.String, in parts: [Swift.Range<Swift.Int>]) -> Swift.Range<Swift.Int>? {
            parts.first { isNamed($0) && tokens[$0.lowerBound] == .name(name) }.map { $0.lowerBound + 2..<$0.upperBound }
        }

        private func receiver(before index: Swift.Int) -> Swift.Range<Swift.Int>? {
            guard token(index - 1) == .character(".") else { return nil }
            var start = index - 1
            while start > 0 {
                guard let step = primary(endingAt: start - 1) else { break }
                start = step
                guard token(start - 1) == .character(".") else { break }
                start -= 1
            }
            return start < index - 1 ? start..<index - 1 : nil
        }

        private func primary(endingAt index: Swift.Int) -> Swift.Int? {
            var step = index
            while let open = partners[step], open < step {
                step = open
                if case .name? = token(open - 1) { return open - 1 }
                guard let before = partners[open - 1], before < open - 1 else { return open }
                step = open - 1
            }
            if case .symbol? = token(step) { return nil }
            return token(step) == .line ? nil : step
        }

        private func module(_ range: Swift.Range<Swift.Int>) -> Swift.String? {
            var words: [Swift.String] = []
            for token in tokens[range] {
                if case .name(let name) = token {
                    words.append(name)
                } else if token != .character(".") {
                    return nil
                }
            }
            return words.joined(separator: ".")
        }
    }
#endif
