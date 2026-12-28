#if Command
    public import Git
    public import Fleet

    extension Fleet.Repository.Policy {
        public enum Index {}
    }

    extension Fleet.Repository.Policy.Index {
        public static func findings(
            in tracked: [Git.Path],
            repository: Fleet::Fleet.Repository.Slug,
            class: Swift.String,
            description: Swift.String? = nil,
            contents: (Git.Path) -> Swift.String? = { _ in nil }
        ) -> [Finding] {
            let tooling = Fleet.Repository.Policy.Tooling.findings(in: tracked).map { path in
                Finding(code: "TOOL-STATE-001", message: Fleet.Repository.Policy.Tooling.message(path), refuses: true)
            }
            let prose = Fleet.Repository.Policy.Prose.findings(in: tracked, repository: repository).map { path in
                Finding(code: "PROSE-001", message: Fleet.Repository.Policy.Prose.message(path), refuses: false)
            }
            let kinds = Fleet.Repository.Policy.Tracked.findings(in: tracked, class: `class`).map { path in
                Finding(code: "FILE-KIND-001", message: Fleet.Repository.Policy.Tracked.message(path, class: `class`), refuses: true)
            }
            let names = Fleet.Repository.Policy.Name.messages(in: tracked).map { message in
                Finding(code: "FILE-NAME-001", message: message, refuses: true)
            }
            let notices = Fleet.Repository.Policy.Notices.findings(in: tracked, repository: repository, contents: contents)
            let vendored = Fleet.Repository.Policy.Vendored.findings(in: tracked)
            let claims = claimed(in: tracked, description: description, contents: contents)
            let quotations = quoted(in: tracked, repository: repository, contents: contents)
            return tooling + prose + kinds + names + notices + vendored + claims + quotations
        }

        static func claimed(
            in tracked: [Git.Path],
            description: Swift.String?,
            contents: (Git.Path) -> Swift.String?
        ) -> [Finding] {
            let readmes = tracked.filter { $0.description.split(separator: "/").last == "README.md" }
            let texts = [("the description", description ?? "")] + readmes.map { ($0.description, contents($0) ?? "") }
            return texts.flatMap { place, text in
                Fleet.Repository.Policy.Claim.found(in: text).map { claim in
                    Finding(
                        code: "CLAIM-001",
                        message: "`\(place)` says `\(claim)`; say what the package implements or is designed to meet.",
                        refuses: false
                    )
                }
            }
        }

        static func quoted(
            in tracked: [Git.Path],
            repository: Fleet::Fleet.Repository.Slug,
            contents: (Git.Path) -> Swift.String?
        ) -> [Finding] {
            guard Fleet.Repository.Policy.Quotation.covers(repository) else { return [] }
            return tracked.flatMap { path -> [Finding] in
                let name = path.description
                let readme = name.split(separator: "/").last == "README.md"
                guard readme || name.hasSuffix(".swift") else { return [] }
                let text = contents(path) ?? ""
                let prose = readme ? text : Fleet.Repository.Policy.Quotation.comments(of: text)
                return Fleet.Repository.Policy.Quotation.found(in: prose).map { start in
                    Finding(
                        code: "QUOTE-001",
                        message: "`\(name)` quotes more than ten words (`\(start) …`) in a package of a body that allows no such "
                            + "quotation without permission; say it in own words.",
                        refuses: false
                    )
                }
            }
        }
    }
#endif
