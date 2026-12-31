#if Command && !os(Windows)
    import File_System
    import Fleet

    extension Fleet.Shell.Script.Evaluator {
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
                let isFolder = path.hasSuffix("/") || Fleet.Shell.Disk.isFolder(File.Path(checking: Fleet.Shell.Script.Value.path(script.folder.description, path)))
                result.paths += isFolder ? sources.map { Fleet.Shell.Script.Value.path(path, Fleet.Shell.name(of: .init($0)).text) } : [path]
            }
        }

        private func arguments(after index: Swift.Int) -> Swift.Range<Swift.Int>? {
            let start = index &+ 1
            if isToken(start, "(") { return inside(start) }
            guard script.language == .ruby, isToken(index &- 1, "."), let next = token(start), next != .line else { return nil }
            if case .symbol = next { return nil }
            return span(start, end(of: start) { [.line, .character(";"), .name("do")].contains($0) })
        }

        private func isNamed(_ range: Swift.Range<Swift.Int>) -> Swift.Bool {
            guard case .name? = token(range.lowerBound) else { return false }
            return isToken(range.lowerBound &+ 1, "=") && !isToken(range.lowerBound &+ 2, "=")
        }

        private func named(_ name: Swift.String, in parts: [Swift.Range<Swift.Int>]) -> Swift.Range<Swift.Int>? {
            parts.first { isNamed($0) && token($0.lowerBound) == .name(name) }.map { span($0.lowerBound &+ 2, $0.upperBound) }
        }

        private func receiver(before index: Swift.Int) -> Swift.Range<Swift.Int>? {
            let dot = index &- 1
            guard isToken(dot, ".") else { return nil }
            var start = dot
            while start > 0 {
                guard let step = primary(endingAt: start &- 1) else { break }
                start = step
                guard isToken(start &- 1, ".") else { break }
                start &-= 1
            }
            return start < dot ? span(start, dot) : nil
        }

        private func primary(endingAt index: Swift.Int) -> Swift.Int? {
            var step = index
            var start: Swift.Int?
            while let open = partners[step], open < step {
                step = open &- 1
                if case .name? = token(step) { return step }
                start = open
            }
            if let start { return start }
            if case .symbol? = token(step) { return nil }
            return token(step) == .line ? nil : step
        }

        private func module(_ range: Swift.Range<Swift.Int>) -> Swift.String? {
            var words: [Swift.String] = []
            for index in range {
                if case .name(let name)? = token(index) {
                    words.append(name)
                } else if !isToken(index, ".") {
                    return nil
                }
            }
            return words.joined(separator: ".")
        }
    }
#endif
