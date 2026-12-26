#if Command && !os(Windows)
    import Rule

    extension Rule.Shell.Script.Evaluator {
        func extend(
            _ value: inout Rule.Shell.Script.Value?,
            _ chain: inout Swift.String?,
            _ cursor: inout Swift.Int,
            _ end: Swift.Int
        ) -> Swift.Bool {
            if tokens[cursor] == .character(".") {
                guard cursor + 1 < end, case .name(let member) = tokens[cursor + 1] else { return false }
                cursor += 2
                guard let known = value else {
                    chain = chain.map { $0 + "." + member }
                    return true
                }
                if cursor < end, tokens[cursor] == .character("("), let close = partners[cursor], close > cursor {
                    value = called(member, on: known, with: parts(cursor + 1..<close))
                    cursor = close + 1
                } else {
                    value = property(member, of: known)
                }
                return true
            }
            let isCall = tokens[cursor] == .character("(")
            guard isCall || tokens[cursor] == .character("["), let close = partners[cursor], close > cursor else { return false }
            if isCall {
                value = value == nil ? chain.flatMap { called($0, with: parts(cursor + 1..<close)) } : nil
            } else {
                value = (value ?? listed(chain)).flatMap { element(cursor + 1..<close, of: $0) }
            }
            chain = nil
            cursor = close + 1
            return true
        }

        private func element(_ range: Swift.Range<Swift.Int>, of list: Rule.Shell.Script.Value) -> Rule.Shell.Script.Value? {
            guard list.isList, !range.isEmpty, case .number(let index)? = token(range.lowerBound) else { return nil }
            guard range.count == 1 else { return .init(texts: Swift.Array(list.texts.dropFirst(index)), isList: true) }
            return list.texts.indices.contains(index) ? .init(list.texts[index]) : nil
        }

        private func property(_ name: Swift.String, of value: Rule.Shell.Script.Value) -> Rule.Shell.Script.Value? {
            switch name {
            case "parent", "dirname": value.mapped(Rule.Shell.folder)
            case "to_s", "to_path": value
            default: nil
            }
        }

        private func called(
            _ name: Swift.String,
            on value: Rule.Shell.Script.Value,
            with parts: [Swift.Range<Swift.Int>]
        ) -> Rule.Shell.Script.Value? {
            switch name {
            case "resolve", "absolute", "as_posix", "toString", "to_s", "strip", "trim", "sort": value
            case "expanduser": value.mapped(expanded)
            case "joinpath", "join": joined(value, parts[...])
            case "slice": parts.first.flatMap { element($0.lowerBound..<$0.lowerBound + 2, of: value) }
            default: nil
            }
        }

        private func called(_ name: Swift.String, with parts: [Swift.Range<Swift.Int>]) -> Rule.Shell.Script.Value? {
            let first = parts.first.flatMap { value($0) }
            switch name {
            case "Path", "pathlib.Path", "PurePath", "Pathname", "Pathname.new", "os.path.join", "path.join", "File.join", "path.resolve",
                "os.path.normpath", "os.path.abspath", "os.path.realpath", "os.fspath", "path.normalize", "str", "String":
                return parts.isEmpty ? .init(script.folder) : first.flatMap { joined($0, parts.dropFirst()) }

            case "os.path.expanduser", "File.expand_path": return first?.mapped(expanded)
            case "os.path.dirname", "path.dirname", "File.dirname": return first?.mapped(Rule.Shell.folder)
            case "sorted", "list", "set", "tuple", "Array.from": return first
            case "os.getcwd", "Path.cwd", "pathlib.Path.cwd", "process.cwd", "Dir.pwd": return .init(script.folder)
            case "Path.home", "pathlib.Path.home", "os.homedir", "Dir.home": return .init(script.home)
            default: return nil
            }
        }

        private func joined(
            _ value: Rule.Shell.Script.Value,
            _ parts: Swift.ArraySlice<Swift.Range<Swift.Int>>
        ) -> Rule.Shell.Script.Value? {
            var value = value
            for part in parts {
                guard let next = self.value(part), let joined = value.joined(next, Rule.Shell.Script.Value.path) else { return nil }
                value = joined
            }
            return value
        }

        private func expanded(_ path: Swift.String) -> Swift.String {
            path == "~" || path.hasPrefix("~/") ? script.home + path.dropFirst() : path
        }
    }
#endif
