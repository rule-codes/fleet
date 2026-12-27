#if Command
    public import Git
    public import Rule

    extension Rule.Repository.Policy {
        public enum Notices {}
    }

    extension Rule.Repository.Policy.Notices {
        public static let file = "NOTICE.md"

        public static func findings(
            in tracked: [Git.Path],
            repository: Rule::Rule.Repository.Slug,
            contents: (Git.Path) -> Swift.String?
        ) -> [Rule.Repository.Policy.Index.Finding] {
            let paths = tracked.map(\.description)
            let roots = paths.filter { $0.hasSuffix("/Package.swift") }.map { Swift.String($0.dropLast("Package.swift".count)) }
            let sources = paths.filter { $0.hasSuffix(".swift") && !$0.hasSuffix("Package.swift") }
            var evidence: [Swift.String: [Rule.Repository.Policy.Body: Swift.String]] = [:]
            for path in sources {
                let root = roots.filter { path.hasPrefix($0) }.max { $0.count < $1.count } ?? ""
                let relative = path.dropFirst(root.count)
                guard relative.hasPrefix("Sources/") || relative.hasPrefix("Tests/") else { continue }
                let lines = read(path, contents).split(whereSeparator: \.isNewline)
                for body in Rule.Repository.Policy.Body.all where evidence[root]?[body] == nil {
                    if root.isEmpty, relative.hasPrefix("Sources/"), body.covers(repository.name) {
                        evidence[root, default: [:]][body] = "a package of the body"
                    } else if relative.hasPrefix("Sources/"), body.named(by: relative) {
                        evidence[root, default: [:]][body] = "`\(path)`"
                    } else if lines.contains(where: { body.cited(in: $0) }) {
                        evidence[root, default: [:]][body] = "the source `\(path)` names"
                    }
                }
            }
            return evidence.keys.sorted().flatMap { root in
                let notice = [root + file, file].lazy.filter { paths.contains($0) }.first.map { read($0, contents) } ?? ""
                return Rule.Repository.Policy.Body.all.compactMap { body -> Rule.Repository.Policy.Index.Finding? in
                    guard let found = evidence[root]?[body], !notice.contains(body.marker) else { return nil }
                    let text = body.notice == nil ? "whose text rule.codes has not read, at \(body.address)" : "read at \(body.address)"
                    return Rule.Repository.Policy.Index.Finding(
                        code: "NOTICE-001",
                        message: "`\(root)\(file)` does not hold the notice of \(body.name) (`\(body.marker)`), \(text); the package "
                            + "holds its material: \(found).",
                        refuses: false
                    )
                }
            }
        }

        static func read(_ path: Swift.String, _ contents: (Git.Path) -> Swift.String?) -> Swift.String {
            do throws(Git.Path.Error) {
                return contents(try Git.Path(path)) ?? ""
            } catch {
                return ""
            }
        }
    }
#endif
