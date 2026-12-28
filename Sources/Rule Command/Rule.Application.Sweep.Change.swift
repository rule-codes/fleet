#if Command
    import NIST_FIPS_180
    package import Command
    import Console
    import Git
    import Process
    import Process_Current
    import Product_Macro
    package import Rule
    import Rule_Composition
    import Rule_Sweep

    extension Rule.Application.Sweep {
        @Memberwise
        package struct Change: Sendable, Command::Command.`Protocol` {
            package var repository: Swift.String = ""
            package var before: Swift.String = ""
            package var after: Swift.String = ""
            package var work: Swift.String = "work"
            package var fleet: Swift.String = "fleet"
            package var sweeps: Swift.String = "work/sweeps"
        }
    }

    extension Rule.Application.Sweep.Change {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "change",
                abstract: "Make the two lists that measure every dependent of a repository before and after a change of it.",
                discussion: """
                    <repository> is a repository of <work>/heads.json. Each list holds, as rows, every package that takes \
                    it, itself or beneath another package or in its tests, by <work>/graph.json, and everything those \
                    take, at the commits of heads.json, with <repository> at --before in one and at --after in the other. \
                    The packages from outside have one version in both. --fleet holds the checkouts that rule codes \
                    sweep fetch made. The lists are written to lists/ of --sweeps, a checkout of the branch sweeps; a \
                    sweep of each measures the dependents, and a result that is kept for the same inputs is not measured \
                    again. rule codes sweep compare then judges them. The last lines are before=<digest>, after=<digest> \
                    and dependents=<count>; the digests are empty when no \
                    package takes the repository. The exit status is 0, or 2 when a list could not be made.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.before, name: .long(.literal("before")), placeholder: "commit", help: .init(abstract: "The commit before the change."))
                Command::Command.Option(\.after, name: .long(.literal("after")), placeholder: "commit", help: .init(abstract: "The commit of the change."))
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The sweep's work directory (default: work)."))
                Command::Command.Option(\.fleet, name: .long(.literal("fleet")), placeholder: "directory", help: .init(abstract: "The directory of the checkouts (default: fleet)."))
                Command::Command.Option(\.sweeps, name: .long(.literal("sweeps")), placeholder: "directory", help: .init(abstract: "A checkout of the branch sweeps (default: work/sweeps)."))
                Command::Command.Positional<Self, Swift.String>(\.repository, name: "repository", placeholder: "repository", help: .init(abstract: "The changed repository, name or owner/name."))
            }
        }

        package mutating func run() async throws(Rule::Rule.Error) {
            do throws(Rule::Rule.Error) {
                let lists = try await lists()
                var lines = ["before=", "after=", "dependents=0"]
                if let lists {
                    try Rule.Application.Compose.make("\(sweeps)/lists")
                    for list in [lists.before, lists.after] {
                        try Rule.Application.Compose.write(list.text, at: "\(sweeps)/\(Rule::Rule.Sweep.List.file(list.digest))")
                    }
                    print("dependents: \(lists.before.rows.joined(separator: ", "))")
                    lines = ["before=\(lists.before.digest.hex)", "after=\(lists.after.digest.hex)", "dependents=\(lists.before.rows.count)"]
                } else {
                    print("no package takes \(repository)")
                }
                for line in lines { print(line) }
            } catch {
                Console.Output.error("rule codes sweep change: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        func lists(site: Swift.String = "https://github.com") async throws(Rule::Rule.Error) -> (before: Rule::Rule.Sweep.List, after: Rule::Rule.Sweep.List)? {
            let heads = try Rule.Application.Sweep.heads("\(work)/heads.json")
            let nodes = try Rule.Application.Sweep.graph("\(work)/graph.json")
            let name = Swift.String(repository.split(separator: "/").last ?? "")
            guard let head = heads[name], !repository.contains("/") || repository == "\(head.owner)/\(name)" else {
                throw .configuration("the heads hold no repository \(repository)")
            }
            guard before != after else { throw .configuration("--before and --after are one commit") }
            let rows = Self.dependents(of: name, among: nodes)
            guard !rows.isEmpty else { return nil }
            var changed: [Rule::Rule.Composition.Member] = []
            for commit in [before, after] {
                changed += try await Rule.Application.Tag.members([name], at: [.init(sha: commit, owner: head.owner)], tested: [], in: "\(work)/change-\(commit)", site: site)
            }
            let taken = changed.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion($1.dependencies) }
            let needed = Self.needed(by: rows, and: nodes.map(\.name).filter { taken.contains($0.lowercased()) }, but: name, among: nodes)
            let others = needed.filter { heads[$0] != nil }
            let readable = others.filter { heads[$0]?.isUnreadable != true }
            let members = try await Rule.Application.Tag.members(readable, at: readable.compactMap { heads[$0] }, tested: rows, in: fleet, site: site)
            var packages: [Swift.String: Rule::Rule.Sweep.List.Entry] = [:]
            for (index, member) in changed.enumerated() {
                for entry in try await Rule.Application.Tag.packages(of: members + [member], in: "\(work)/change-\(index)") where packages[entry.name] == nil {
                    packages[entry.name] = entry
                }
            }
            var entries = Swift.Array(packages.values)
            for each in others {
                guard let head = heads[each] else { continue }
                entries.append(try Self.entry(each, at: head.sha, owner: head.owner, role: rows.contains(each) ? .row : .outside))
            }
            return (
                try .init(entries + [try Self.entry(name, at: before, owner: head.owner, role: .outside)]),
                try .init(entries + [try Self.entry(name, at: after, owner: head.owner, role: .outside)])
            )
        }

        private static func entry(
            _ name: Swift.String,
            at commit: Swift.String,
            owner: Swift.String,
            role: Rule::Rule.Sweep.List.Role
        ) throws(Rule::Rule.Error) -> Rule::Rule.Sweep.List.Entry {
            guard let sha = Git.Object.ID(rawValue: commit) else { throw .configuration("\"\(commit)\" is no commit of \(name)") }
            return .init(name: owner == Rule.organization ? name : "\(owner)/\(name)", sha: sha, role: role)
        }
    }

    extension Rule.Application.Sweep.Change {
        static func dependents(of name: Swift.String, among nodes: [Rule::Rule.Composition.Plan.Node]) -> Swift.Set<Swift.String> {
            var reached: Swift.Set<Swift.String> = [name]
            var next = [name]
            while let taken = next.popLast() {
                for node in nodes where node.dependencies.contains(taken) || node.nested.contains(taken) {
                    if reached.insert(node.name).inserted { next.append(node.name) }
                }
            }
            return reached.subtracting([name])
        }

        static func needed(
            by rows: Swift.Set<Swift.String>,
            and taken: [Swift.String],
            but name: Swift.String,
            among nodes: [Rule::Rule.Composition.Plan.Node]
        ) -> [Swift.String] {
            let graph = Swift.Dictionary(nodes.map { ($0.name, $0.dependencies + $0.nested) }, uniquingKeysWith: { first, _ in first })
            var reached: Swift.Set<Swift.String> = [name]
            var next = rows + taken
            while let each = next.popLast() {
                if reached.insert(each).inserted { next += graph[each] ?? [] }
            }
            return reached.subtracting([name]).sorted()
        }
    }
#endif
