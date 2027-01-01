#if Command
    package import Command
    import Environment
    import File_System
    import Git
    import Git_Client
    import JSON
    import Package_Manager
    import Package_Manager_Model
    import Process
    package import Fleet
    import Fleet_Composition
    import Fleet_Manifest
    import Fleet_Fork
    import Fleet_Source

    extension Fleet.Application {
        package struct Fork: Fleet.Application.Selection {
            package let step: any Command::Command.`Protocol`
            package let body: Body

            package init(step: some Command::Command.`Protocol`, body: @escaping Body) {
                self.step = step
                self.body = body
            }
        }
    }

    extension Fleet.Application.Fork {
        package static var configuration: Command::Command.Configuration {
            .init(name: "fork", abstract: "Check a fork against the library from outside whose API it gives.")
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Subcommand.Group {
                    Self.step(Closure())
                    Self.step(Eval())
                    Self.step(Follow())
                    Self.step(Oracle())
                    Self.step(Input())
                    Self.step(Own())
                    Self.step(Surface())
                    Self.step(Grew())
                    Self.step(Upstreams())
                    Self.step(Issues())
                    Self.step(Baselines())
                }
            }
        }
    }

    extension Fleet.Application.Fork {
        static func subject(
            of directory: Swift.String,
            inventory: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (subject: Fleet::Fleet.Fork.Oracle.Subject, checkout: Swift.String) {
            let checkout = try Fleet.Application.Rename.resolved(directory)
            let git = Git.Client()
            let remote: Swift.String
            let revision: Git::Git.Object.ID
            do throws(Git.Client.Error) {
                remote = try git.remote("origin", at: checkout)
                revision = try git.head(at: checkout)
            } catch {
                throw .repository("cannot read the Git checkout at \(checkout): \(Fleet.Application.Sweep.text(error))")
            }
            guard let repository = Fleet::Fleet.Repository.Slug(remote: remote) else {
                throw .repository("cannot tell the repository from origin's URL \(remote); expected …/owner/name")
            }
            let row = try await Self.inventory(inventory)["\(repository)"]
            guard let row, row.kind == "fork", let upstream = row.upstream, let matches = row.matches else {
                throw .configuration("rule.codes' inventory states no fork \(repository) with an upstream and the version it matches")
            }
            let subject = Fleet::Fleet.Fork.Oracle.Subject(
                repository: repository,
                revision: revision,
                upstream: upstream,
                matches: matches
            )
            return (subject, "\(checkout)")
        }

        static func work(_ stated: Swift.String, tool: Swift.String, for repository: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String {
            let base = stated.isEmpty ? "\(Environment.read("TMPDIR") ?? "/tmp")/rule-fork-\(tool)" : stated
            let text = "\(base)/\(Swift.String(repository.map { $0 == "/" ? "-" : $0 }))"
            try Fleet.Application.Compose.make(text)
            return "\(try Fleet.Application.Rename.resolved(text))"
        }

        static func clone(_ upstream: Swift.String, at version: Swift.String, to directory: Swift.String) throws(Fleet::Fleet.Error) {
            let path = try Fleet.Application.Compose.path(directory)
            var last = ""
            for tag in [version, "v\(version)"] {
                Fleet.Application.Sweep.remove(directory)
                guard let branch = Git.Branch(rawValue: tag) else {
                    last = "\(tag) is not a name Git takes for a tag"
                    continue
                }
                do throws(Git.Client.Error) {
                    try Git.Client().clone(upstream, branch: branch, depth: .one, to: path)
                    return
                } catch {
                    last = Fleet.Application.Sweep.text(error)
                }
            }
            throw .repository("cannot clone \(upstream) at the tag \(version) or v\(version): \(last)")
        }
    }

    extension Fleet.Application.Fork {
        static let waits: [Swift.UInt8] = Fleet.Inventory.waits + [30, 60, 60, 60, 60, 60, 60, 60]

        static func inventory(
            _ path: Swift.String,
            clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock()
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Inventory {
            try await Fleet.Inventory.obtain(path, waits: waits, clock: clock)
        }
    }

    extension Fleet.Application.Fork {
        static func accepted(of checkout: Swift.String) -> Fleet::Fleet.Fork.Accepted {
            guard let readme = Fleet.CI.Command.text(atPath: "\(checkout)/README.md") else { return .init() }
            return Fleet::Fleet.Fork.Accepted(readme: readme)
        }

        static func accepted(
            of repository: Fleet::Fleet.Repository.Slug,
            at checkout: Swift.String,
            inventory: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Fork.Accepted {
            accepted(of: checkout, stating: try await Self.inventory(inventory)["\(repository)"]?.differences ?? [])
        }

        static func accepted(of checkout: Swift.String, stating differences: [Swift.String]) -> Fleet::Fleet.Fork.Accepted {
            differences.isEmpty ? accepted(of: checkout) : .init(stated: differences)
        }

        static func lines(
            _ accepted: Fleet::Fleet.Fork.Accepted,
            stale: [Fleet::Fleet.Fork.Difference],
            of subject: Fleet::Fleet.Fork.Oracle.Subject
        ) -> Swift.String {
            let lines = stale + accepted.faulty + accepted.unchecked
            for difference in lines { print(difference.message) }
            return lines.map { $0.json(of: subject).serialize() + "\n" }.joined()
        }
    }

    extension Fleet.Application.Fork {
        static func unfinished(
            _ accepted: Fleet::Fleet.Fork.Accepted,
            of subject: Fleet::Fleet.Fork.Oracle.Subject,
            inventory: Swift.String,
            tool: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (lines: Swift.String, failed: Swift.Bool) {
            guard !accepted.fallbacks.isEmpty else { return ("", false) }
            let packages = try await Self.inventory(inventory)
            let fallbacks = await Self.fallbacks(of: accepted, packages: packages)
            for fallback in fallbacks { print(fallback.message) }
            if let summary = Fleet::Fleet.Fork.Fallback.summary(fallbacks, of: subject) {
                print("rule codes fork \(tool): \(summary)")
            }
            return (fallbacks.map { $0.json(of: subject).serialize() + "\n" }.joined(), fallbacks.contains(where: \.standing.fails))
        }

        static func fallbacks(
            of accepted: Fleet::Fleet.Fork.Accepted,
            packages: Fleet::Fleet.Inventory,
            state: @Sendable (Fleet.Application.Issue) async -> Fleet.Application.Issue.State = { await Fleet.Application.Issue.state(of: $0) }
        ) async -> [Fleet::Fleet.Fork.Fallback] {
            var states: [Fleet.Application.Issue: Fleet.Application.Issue.State] = [:]
            var fallbacks: [Fleet::Fleet.Fork.Fallback] = []
            for difference in accepted.fallbacks {
                var standings: [Fleet::Fleet.Fork.Fallback.Standing] = []
                for issue in Fleet.Application.Issue.named(in: difference.text) + Fleet.Application.Issue.linked(in: difference.text) {
                    let name = "\(issue.repository)#\(issue.number)"
                    guard Self.isPackage(issue.repository, in: packages) else {
                        standings.append(.foreign(name))
                        continue
                    }
                    let found: Fleet.Application.Issue.State = if let known = states[issue] { known } else { await state(issue) }
                    states[issue] = found
                    switch found {
                    case .open: standings.append(.open(name))
                    case .closed: standings.append(.closed(name))
                    case .unread: standings.append(.unread(name))
                    }
                }
                fallbacks.append(.init(difference: difference, standing: .init(among: standings)))
            }
            return fallbacks
        }

        static func isPackage(_ repository: Swift.String, in packages: Fleet::Fleet.Inventory) -> Swift.Bool {
            guard let row = packages[repository], !row.archived else { return false }
            return row.repository.owner.lowercased() == "rule-codes" && row.kind != "control" && row.kind != "none"
        }
    }

    extension Fleet.Application.Fork {
        static func standing(
            _ standing: Fleet::Fleet.Repository.Standing,
            of row: Fleet::Fleet.Inventory.Row?,
            at root: Swift.String
        ) -> (standing: Fleet::Fleet.Repository.Standing, line: Swift.String?) {
            guard standing.fork, let row else { return (standing, nil) }
            let traits = defaults(standing, of: row)
            guard let upstream = row.upstream else { return traits }
            let surface = surface(traits.standing, of: row, from: upstream, at: root)
            let lines = [traits.line, surface.line].compactMap { $0 }
            return (surface.standing, lines.isEmpty ? nil : lines.joined(separator: "\n"))
        }

        private static func defaults(
            _ standing: Fleet::Fleet.Repository.Standing,
            of row: Fleet::Fleet.Inventory.Row
        ) -> (standing: Fleet::Fleet.Repository.Standing, line: Swift.String?) {
            guard let upstream = row.upstream, let matches = row.matches else {
                return (
                    standing,
                    "rule codes lint: cannot read an upstream's default traits: rule.codes' inventory states no upstream and matched "
                        + "version for \(row.repository)"
                )
            }
            let directory: Swift.String
            do throws(Fleet::Fleet.Error) {
                directory = try work("", tool: "upstream", for: row.repository.description)
                try clone(upstream, at: matches, to: directory)
            } catch {
                return (standing, "rule codes lint: cannot read the default traits of \(upstream) \(matches): \(error)")
            }
            defer { Fleet.Application.Sweep.remove(directory) }
            guard let manifest = Fleet.CI.Command.text(atPath: "\(directory)/Package.swift") else {
                return (standing, "rule codes lint: \(upstream) \(matches) has no readable Package.swift")
            }
            guard let defaults = Manifest.defaults(in: manifest) ?? computed(at: directory) else {
                return (standing, "rule codes lint: \(upstream) \(matches) states no one list of default traits")
            }
            return (standing.with(defaults: defaults), nil)
        }

        private static func computed(at directory: Swift.String) -> Swift.Set<Swift.String>? {
            Fleet.Application.Version.Release.output(Package.Manager.launcher, ["swift", "package", "--package-path", directory, "dump-package"])
                .flatMap(defaults(dumped:))
        }

        static func tell(_ text: Swift.String) {
            for line in Fleet::Fleet.Composition.Log.resolved(in: text) { print(line) }
        }

        static func declares(_ clone: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let isNamed = Surface.entries(of: clone).contains { entry in
                entry.hasPrefix("Package") && entry.hasSuffix(".swift") && Fleet.CI.Command.text(atPath: "\(clone)/\(entry)")?.contains("traits") == true
            }
            guard isNamed else { return false }
            return Fleet::Fleet.Fork.Traits(dump: try await dumped(clone)).isDeclared
        }

        static func dumped(_ checkout: Swift.String) async throws(Fleet::Fleet.Error) -> JSON {
            let dump = try await Fleet.Application.Errors.Found.swift(["package", "dump-package"], in: checkout, isStamped: false)
            guard dump.code == 0 else { throw .process("swift package dump-package in \(checkout) exited with \(dump.code)") }
            do throws(JSON.Error) {
                return try JSON.parse(Swift.String(dump.text.drop { $0 != "{" }))
            } catch {
                throw .process("swift package dump-package in \(checkout) wrote no JSON: \(error)")
            }
        }

        static func defaults(dumped: Swift.String) -> Swift.Set<Swift.String>? {
            let traits = Fleet.Application.Sweep.Start.parsed(dumped)?["traits"].array
            guard let declared = traits?.first(where: { Swift.String($0["name"]) == "default" }) else { return nil }
            return declared["enabledTraits"].array.map { Swift.Set($0.compactMap { Swift.String($0) }) }
        }

        private static func surface(
            _ standing: Fleet::Fleet.Repository.Standing,
            of row: Fleet::Fleet.Inventory.Row,
            from upstream: Swift.String,
            at root: Swift.String
        ) -> (standing: Fleet::Fleet.Repository.Standing, line: Swift.String?) {
            guard let baseline = row.baseline else {
                let line = "rule codes lint: rule.codes' inventory states no baseline of \(upstream), so findings on its API count"
                return (standing, line)
            }
            do throws(Fleet::Fleet.Error) {
                let directory = try work("", tool: "baseline", for: row.repository.description)
                try fetch(upstream, commit: baseline, to: directory)
                defer { Fleet.Application.Sweep.remove(directory) }
                let layout = try Fleet.Application.Fork.Own.layout(of: directory)
                let files = try Fleet.Application.Fork.Own.sources(of: directory, in: layout)
                let paths = try Fleet.Application.Fork.Own.paths(of: directory, under: "")
                var surface = Fleet::Fleet.Source.Surface.upstream(of: files, beside: paths, in: layout?.folders ?? [:])
                surface.folders = try Fleet.Application.Fork.Own.layout(of: root)?.folders ?? [:]
                let kept = Fleet::Fleet.Source.Surface.Kept(readme: Fleet.CI.Command.text(atPath: "\(root)/README.md") ?? "")
                surface.kept = kept.files(of: files) { Fleet.CI.Command.text(atPath: "\(root)/\($0)") }
                surface.kept.formUnion(unchanged(tests: paths, in: layout, of: directory, at: root))
                return (standing.with(upstream: surface), nil)
            } catch {
                let line = "rule codes lint: cannot read \(upstream) at \(baseline), so findings on its API count: \(error)"
                return (standing, line)
            }
        }

        private static func unchanged(
            tests paths: [Swift.String],
            in layout: Fleet::Fleet.Fork.Layout?,
            of upstream: Swift.String,
            at root: Swift.String
        ) -> Swift.Set<Swift.String> {
            guard let layout else { return [] }
            return Swift.Set(
                paths.filter { path in
                    guard Git.Path(rawValue: path).map(layout.tests) == true,
                        let original = Fleet.CI.Command.text(atPath: "\(upstream)/\(path)"),
                        let own = Fleet.CI.Command.text(atPath: "\(root)/\(path)")
                    else { return false }
                    return Swift.Array(own.utf8) == Swift.Array(original.utf8)
                }
            )
        }

        static func fetch(_ upstream: Swift.String, commit: Swift.String, to directory: Swift.String) throws(Fleet::Fleet.Error) {
            Fleet.Application.Sweep.remove(directory)
            let path = try Fleet.Application.Compose.path(directory)
            guard let object = Git.Object.ID(rawValue: commit), let ref = Git.Ref.Name(rawValue: "refs/heads/baseline") else {
                throw .configuration("\(commit) is not a commit Git names")
            }
            do throws(Git.Client.Error) {
                let git = Git.Client()
                try git.initialize(at: path, worktree: .created)
                try git.fetch(upstream, object: object, into: ref, depth: .one, at: path)
                try git.checkout(detached: object, at: path)
            } catch {
                throw .repository("cannot fetch \(commit) of \(upstream): \(Fleet.Application.Sweep.text(error))")
            }
        }
    }
#endif
