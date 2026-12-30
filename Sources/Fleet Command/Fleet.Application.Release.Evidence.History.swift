#if Command
    import Fleet

    extension Fleet.Application.Release.Evidence {
        struct History: Swift.Sendable, Swift.Equatable {
            let commits: Swift.Int
            let authors: [Swift.String: Swift.Int]
            let named: Swift.Int
            let first: Swift.String
            let released: Swift.String
        }
    }

    extension Fleet.Application.Release.Evidence.History {
        static let tools = ["claude", "codex", "copilot", "chatgpt", "gpt-", "gemini", "cursor"]

        static let format = "%an%x09%cI%x09%(trailers:key=Co-Authored-By,valueonly,separator=%x2C)%x09%(trailers:key=Generated-by,valueonly,separator=%x2C)"

        init(_ part: Fleet.Application.Release.Evidence.Part, site: Swift.String) async throws(Fleet::Fleet.Error) {
            let git = { (arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String in
                try await Fleet.Application.Release.Derived.git(["-C", part.checkout] + arguments)
            }
            if try await git(["rev-parse", "--is-shallow-repository"]) == "true" {
                _ = try await git(["fetch", "--quiet", "--unshallow", "\(site)/\(part.owner)/\(part.name)", part.sha])
            }
            let time = try await Fleet.Application.Release.Derived.git(
                ["-C", part.checkout, "show", "--no-patch", "--date=format-local:%Y-%m-%dT%H:%M:%SZ", "--format=%cd", part.sha],
                environment: ["TZ=UTC"]
            )
            self.init(log: try await git(["log", "--format=\(Self.format)", part.sha]), released: time)
        }

        init(log: Swift.String, released: Swift.String) {
            var names: [Swift.String] = []
            var named = 0
            var commits = 0
            var first = ""
            for line in log.split(separator: "\n") {
                let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
                guard fields.count >= 2 else { continue }
                commits += 1
                names.append(Swift.String(fields[0]))
                first = Swift.String(fields[1])
                let together = fields.count > 2 ? fields[2].lowercased() : ""
                let generated = fields.count > 3 && !fields[3].isEmpty
                let isAuthor = fields[0].lowercased() == "claude"
                if isAuthor || generated || Self.tools.contains(where: together.contains) { named += 1 }
            }
            let authors = Swift.Dictionary(grouping: names, by: \.self).mapValues(\.count)
            self.init(commits: commits, authors: authors, named: named, first: first, released: released)
        }

        func statement(of part: Fleet.Application.Release.Evidence.Part) -> Swift.String {
            let names = authors.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { "\($0.key) (\($0.value))" }.joined(separator: ", ")
            return """
                # Who made \(part.name) \(part.version)

                ## What the maker states

                A person designed, specified and reviewed rule.codes, and AI tools wrote most of its code. This is said of \
                the work as a whole. It is not counted from this package, and nothing below proves it.

                ## What the history of this package shows

                Read from Git, up to commit \(part.sha).

                - Commits: \(commits), from \(first.prefix(10)) to \(released.prefix(10)).
                - Names Git records as authors, with their commits: \(names).
                - Commits that name an AI tool, as author or in a line of the message: \(named). A commit that names none may still be a tool's work.

                A tool commits under the name of the person who runs it, so an author's name does not say who wrote a line. \
                The history records no design text, review or edit of a person as such. It shows no contribution of a \
                person to this package beyond instruction.

                """
        }
    }
#endif
