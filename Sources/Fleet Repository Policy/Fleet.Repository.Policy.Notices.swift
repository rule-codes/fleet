#if Command
    public import Git
    public import Fleet

    extension Fleet.Repository.Policy {
        public enum Notices {}
    }

    extension Fleet.Repository.Policy.Notices {
        public static let file = "NOTICE.md"

        private static func holdsNothing(_ lines: [Swift.Substring]) -> Swift.Bool {
            lines.allSatisfy { line in
                var rest = line.drop { $0 == " " || $0 == "\t" }
                if rest.isEmpty || rest.hasPrefix("//") || rest == "}" { return true }
                for modifier in ["@_exported ", "public ", "package "] where rest.hasPrefix(modifier) {
                    rest = rest.dropFirst(modifier.count)
                }
                if rest.hasPrefix("import ") { return true }
                if rest.hasPrefix("enum ") {
                    return !rest.contains(":") && (rest.last == "{" || rest.hasSuffix("{}") || rest.hasSuffix("{ }"))
                }
                if rest.hasPrefix("typealias ") { return rest.contains("=") && rest.last != "=" && rest.last != "<" }
                return rest.hasPrefix("extension ") && rest.last == "{" && !rest.contains(":") && !rest.contains(" where ")
            }
        }

        private static func writesValue(_ lines: [Swift.Substring]) -> Swift.Bool {
            lines.contains { line in
                var rest = line[...]
                var isQuoted = false
                var isBackticked = false
                var isInWord = false
                while let character = rest.popFirst() {
                    if isQuoted {
                        if character == "\\" {
                            if rest.popFirst() == "u" { rest = rest.drop { $0 != "}" }.dropFirst() }
                        } else if character == "\"" {
                            isQuoted = false
                        } else if character.isLetter {
                            return true
                        }
                    } else if isBackticked {
                        isBackticked = character != "`"
                    } else if character == "/", rest.first == "/" {
                        return false
                    } else if character.isNumber, !isInWord {
                        return true
                    } else {
                        isQuoted = character == "\""
                        isBackticked = character == "`"
                    }
                    isInWord = character.isLetter || character.isNumber || character == "_" || character == "$"
                }
                return false
            }
        }

        public static func findings(
            in tracked: [Git.Path],
            repository: Fleet::Fleet.Repository.Slug,
            contents: (Git.Path) -> Swift.String?
        ) -> [Fleet.Repository.Policy.Index.Finding] {
            let kept = Swift.Dictionary(tracked.map { ($0.description, $0) }, uniquingKeysWith: { first, _ in first })
            let paths = tracked.map(\.description)
            let roots = paths.filter { $0.hasSuffix("/Package.swift") }.map { Swift.String($0.dropLast("Package.swift".count)) }
            let sources = paths.filter { $0.hasSuffix(".swift") && !$0.hasSuffix("Package.swift") }
            var evidence: [Swift.String: [Fleet.Repository.Policy.Body: Swift.String]] = [:]
            for path in sources {
                let root = roots.filter { path.hasPrefix($0) }.max { $0.count < $1.count } ?? ""
                let relative = path.dropFirst(root.count)
                guard relative.hasPrefix("Sources/") || relative.hasPrefix("Tests/") else { continue }
                let text = kept[path].flatMap(contents)
                let lines = (text ?? "").split(whereSeparator: \.isNewline)
                let mayHold = text == nil || writesValue(lines)
                for body in Fleet.Repository.Policy.Body.all where evidence[root]?[body] == nil {
                    if root.isEmpty, relative.hasPrefix("Sources/"), body.covers(repository), !holdsNothing(lines) {
                        evidence[root, default: [:]][body] = "a package of the body"
                    } else if relative.hasPrefix("Sources/"), mayHold, kept[path].map({ body.named(by: $0) }) == true {
                        evidence[root, default: [:]][body] = "`\(path)`"
                    } else if lines.contains(where: { body.cited(in: $0) }) {
                        evidence[root, default: [:]][body] = "the source `\(path)` names"
                    }
                }
            }
            return evidence.keys.sorted().flatMap { root in
                let notice = [root + file, file].lazy.compactMap { kept[$0] }.first.flatMap(contents) ?? ""
                return Fleet.Repository.Policy.Body.all.compactMap { body -> Fleet.Repository.Policy.Index.Finding? in
                    guard let found = evidence[root]?[body], !notice.contains(body.marker) else { return nil }
                    let addresses = body.notices.map(\.address).joined(separator: ", ")
                    return Fleet.Repository.Policy.Index.Finding(
                        code: "NOTICE-001",
                        message: "`\(root)\(file)` does not hold the notice of \(body.name) (`\(body.marker)`), read at \(addresses); the package "
                            + "holds its material: \(found).",
                        refuses: false
                    )
                }
            }
        }
    }
#endif
