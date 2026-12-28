#if Command && !os(Windows)
    import File_System
    import Fleet

    extension Fleet.Shell.Script.Evaluator {
        func extend(
            _ value: inout Fleet.Shell.Script.Value?,
            _ chain: inout Swift.String?,
            _ cursor: inout Swift.Int,
            _ end: Swift.Int
        ) -> Swift.Bool {
            if isToken(cursor, ".") {
                guard case .name(let member)? = token(cursor &+ 1) else { return false }
                cursor &+= 2
                guard let known = value else {
                    chain = chain.map { $0 + "." + member }
                    return true
                }
                if cursor < end, isToken(cursor, "("), let inside = inside(cursor) {
                    value = called(member, on: known, with: parts(inside))
                    cursor = inside.upperBound &+ 1
                } else {
                    value = property(member, of: known)
                }
                return true
            }
            let isCall = isToken(cursor, "(")
            guard isCall || isToken(cursor, "["), let inside = inside(cursor) else { return false }
            if isCall {
                value = value == nil ? chain.flatMap { called($0, with: parts(inside)) } : nil
            } else {
                value = (value ?? listed(chain)).flatMap { element(inside, of: $0) }
            }
            chain = nil
            cursor = inside.upperBound &+ 1
            return true
        }

        private func element(_ range: Swift.Range<Swift.Int>, of list: Fleet.Shell.Script.Value) -> Fleet.Shell.Script.Value? {
            guard list.isList, !range.isEmpty, case .number(let index)? = token(range.lowerBound) else { return nil }
            guard range.count == 1 else { return .init(texts: Swift.Array(list.texts.dropFirst(Swift.max(0, index))), isList: true) }
            return list.texts.dropFirst(Swift.max(0, index)).first.map { .init($0) }
        }

        private func property(_ name: Swift.String, of value: Fleet.Shell.Script.Value) -> Fleet.Shell.Script.Value? {
            switch name {
            case "parent", "dirname": value.mapped(Fleet.Shell.folder)
            case "to_s", "to_path": value
            default: nil
            }
        }

        private func called(
            _ name: Swift.String,
            on value: Fleet.Shell.Script.Value,
            with parts: [Swift.Range<Swift.Int>]
        ) -> Fleet.Shell.Script.Value? {
            switch name {
            case "resolve", "absolute", "as_posix", "toString", "to_s", "strip", "trim", "sort": value
            case "expanduser": value.mapped(expanded)
            case "joinpath", "join": joined(value, parts[...])
            case "slice": parts.first.flatMap { element(span($0.lowerBound, $0.lowerBound &+ 2), of: value) }
            default: nil
            }
        }

        private func called(_ name: Swift.String, with parts: [Swift.Range<Swift.Int>]) -> Fleet.Shell.Script.Value? {
            let first = parts.first.flatMap { value($0) }
            switch name {
            case "Path", "pathlib.Path", "PurePath", "Pathname", "Pathname.new", "os.path.join", "path.join", "File.join", "path.resolve",
                "os.path.normpath", "os.path.abspath", "os.path.realpath", "os.fspath", "path.normalize", "str", "String":
                return parts.isEmpty ? .init(script.folder.description) : first.flatMap { joined($0, parts.dropFirst()) }

            case "os.path.expanduser", "File.expand_path": return first?.mapped(expanded)
            case "os.path.dirname", "path.dirname", "File.dirname": return first?.mapped(Fleet.Shell.folder)
            case "sorted", "list", "set", "tuple", "Array.from": return first
            case "os.getcwd", "Path.cwd", "pathlib.Path.cwd", "process.cwd", "Dir.pwd": return .init(script.folder.description)
            case "Path.home", "pathlib.Path.home", "os.homedir", "Dir.home": return .init(script.home)
            default: return nil
            }
        }

        private func joined(
            _ value: Fleet.Shell.Script.Value,
            _ parts: Swift.ArraySlice<Swift.Range<Swift.Int>>
        ) -> Fleet.Shell.Script.Value? {
            var value = value
            for part in parts {
                guard let next = self.value(part), let joined = value.joined(next, Fleet.Shell.Script.Value.path) else { return nil }
                value = joined
            }
            return value
        }

        // swift-linter:disable:next raw concept
        // REASON: a string the script holds, which may be empty or no path
        private func expanded(_ path: Swift.String) -> Swift.String {
            path == "~" || path.hasPrefix("~/") ? script.home + path.dropFirst() : path
        }
    }
#endif
