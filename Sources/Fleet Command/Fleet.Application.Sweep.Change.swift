#if Command
    import NIST_FIPS_180
    package import Command
    import Console
    import Git
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Change: Sendable, Command::Command.`Protocol` {
            package var repository: Swift.String = ""
            package var before: Swift.String = ""
            package var after: Swift.String = ""
            package var work: Swift.String = "work"
            package var fleet: Swift.String = "fleet"
            package var sweeps: Swift.String = "work/sweeps"
            package var also: [Swift.String] = []
            package var others: [Swift.String] = []
        }
    }

    extension Fleet.Application.Sweep.Change {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "change",
                abstract: "Make the two lists that measure every dependent of the changed repositories before and after a change.",
                discussion: """
                    <repository> is a repository of <work>/heads.json. Each list holds, as rows, every package that takes \
                    it, itself or beneath another package or in its tests, by <work>/graph.json, and everything those \
                    take, at the commits of heads.json, with <repository> at --before in one and at --after in the other. \
                    One change that stands in several repositories is judged as one set: name each further repository with \
                    --also "<repository> <before> <after>". The rows are then the dependents of all of them, and each \
                    changed repository is at its commit before in one list and after in the other. \
                    Changes of several jobs are measured together: name each further change with --other, its repositories \
                    separated by commas. The list before then has the oldest commit before of each repository and the list after the newest \
                    commit after, by the time of the commits, and groups/ of --sweeps gets the changes in that order with the dependents of \
                    each, by which rule codes sweep compare finds the change that breaks a dependent. \
                    The packages from outside have one version in both. A dependent that asks a trait which a changed \
                    repository does not declare at one of the commits stays a row of both lists: only the versions \
                    from outside are then resolved without it on that side, and its sweep finds it red there. --fleet holds the checkouts that rule codes \
                    sweep fetch made. The lists are written to lists/ of --sweeps, a checkout of the branch sweeps; a \
                    sweep of each measures the dependents, and a result that is kept for the same inputs is not measured \
                    again. rule codes sweep compare then judges them. The last lines are before=<digest>, after=<digest> \
                    and dependents=<count>; the digests are empty when no \
                    package takes the repository, and the answer of rule codes sweep compare is then written at once, \
                    with no dependent: to comparisons/ of --sweeps. The exit status is 0, or 2 when a list could not be made.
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
                Command::Command.Option<Self, Swift.String>.Many(
                    \.also,
                    name: .long(.literal("also")),
                    placeholder: "change",
                    help: .init(abstract: "A further changed repository as \"<repository> <before> <after>\". Repeat it.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.others,
                    name: .long(.literal("other")),
                    placeholder: "change",
                    help: .init(abstract: "A further change measured together with this one, as \"<repository> <before> <after>\", its repositories separated by commas. Repeat it.")
                )
                Command::Command.Positional<Self, Swift.String>(\.repository, name: "repository", placeholder: "repository", help: .init(abstract: "The changed repository, name or owner/name."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                let lists = try await lists()
                var lines = ["before=", "after=", "dependents=0"]
                if let lists {
                    try Fleet.Application.Compose.make("\(sweeps)/lists")
                    for list in [lists.before, lists.after] {
                        try Fleet.Application.Compose.write(list.text, at: "\(sweeps)/\(Fleet::Fleet.Sweep.List.file(list.digest))")
                    }
                    if !others.isEmpty {
                        try Fleet.Application.Compose.make("\(sweeps)/groups")
                        try Fleet.Application.Compose.write(
                            lists.changes.text,
                            at: "\(sweeps)/\(Fleet::Fleet.Sweep.Batch.file(lists.before.digest, lists.after.digest))"
                        )
                    }
                    print("dependents: \(lists.before.rows.joined(separator: ", "))")
                    lines = ["before=\(lists.before.digest.hex)", "after=\(lists.after.digest.hex)", "dependents=\(lists.before.rows.count)"]
                } else {
                    _ = try Fleet.Application.Sweep.Compare.write(try answers(), to: sweeps)
                    print("no package takes \(repository)")
                }
                for line in lines { print(line) }
            } catch {
                Console.Output.error("rule codes sweep change: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        private func stated(among heads: [Swift.String: Fleet.Application.Sweep.Head]) throws(Fleet::Fleet.Error) -> [[Stated]] {
            func stated(_ texts: [Swift.String], as option: Swift.String) throws(Fleet::Fleet.Error) -> [Stated] {
                var change: [Stated] = []
                for text in texts {
                    let words = text.split(whereSeparator: \.isWhitespace).map(Swift.String.init)
                    guard words.count == 3 else { throw .configuration("\(option) \"\(text)\" is not \"<repository> <before> <after>\"") }
                    let name = Swift.String(words[0].split(separator: "/").last ?? "")
                    guard let head = heads[name], !words[0].contains("/") || words[0] == "\(head.owner)/\(name)" else {
                        throw .configuration("the heads hold no repository \(words[0])")
                    }
                    guard words[1] != words[2] else { throw .configuration("--before and --after of \(name) are one commit") }
                    guard !change.contains(where: { $0.name == name }) else { throw .configuration("\(name) is changed twice") }
                    change.append(.init(name: name, owner: head.owner, before: words[1], after: words[2]))
                }
                return change
            }
            var changes = [try stated(["\(repository) \(before) \(after)"] + also, as: "--also")]
            for other in others { changes.append(try stated(other.split(separator: ",").map(Swift.String.init), as: "--other")) }
            return changes
        }

        func answers() throws(Fleet::Fleet.Error) -> [Sweep::Sweep.Comparison] {
            var answers: [Sweep::Sweep.Comparison] = []
            for change in try stated(among: try Fleet.Application.Sweep.heads("\(work)/heads.json")).joined() {
                let move = try change.move(at: [:])
                answers.append(.init(name: change.name, owner: change.owner, before: move.before, after: move.after, dependents: []))
            }
            return answers
        }

        func lists(
            site: Swift.String = "https://github.com",
            asking: @escaping @Sendable (Swift.String) async -> Fleet.Application.Sweep.Fetch.Answer = Fleet.Application.Sweep.Fetch.answer
        ) async throws(Fleet::Fleet.Error) -> (before: Fleet::Fleet.Sweep.List, after: Fleet::Fleet.Sweep.List, changes: Fleet::Fleet.Sweep.Batch)? {
            let heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
            let nodes = try Fleet.Application.Sweep.graph("\(work)/graph.json")
            let stated = try stated(among: heads)
            let times = try await Self.times(of: stated.count > 1 ? stated.flatMap(\.self) : [], in: "\(work)/times", site: site)
            let changes = Stated.whole(stated.flatMap(\.self), at: times)
            var renames = Fleet.Application.Sweep.renames(in: heads)
            let names = changes.map(\.name)
            let rows = names.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion(Self.dependents(of: $1, among: nodes)) }
            guard !rows.isEmpty else { return nil }
            var sides = try await self.sides(of: changes, tested: rows.intersection(names), site: site, renames: renames)
            let former = Self.strangers(among: sides.flatMap(\.self), at: heads, renamed: renames)
            let present = await Fleet.Application.Sweep.Fetch.present(of: former, at: heads, asking: asking).present
            if !present.isEmpty {
                for (name, slug) in present.sorted(by: { $0.key < $1.key }) { print("\(name) is now \(slug)") }
                renames = .init(present.reduce(into: renames.present) { $0[$1.key] = $1.value })
                sides = try await self.sides(of: changes, tested: rows.intersection(names), site: site, renames: renames)
            }
            let taken = sides.joined().reduce(into: Swift.Set<Swift.String>()) { $0.formUnion($1.dependencies) }
            let needed = Self.needed(by: rows, and: nodes.map(\.name).filter { taken.contains($0.lowercased()) }, but: Swift.Set(names), among: nodes)
            let others = needed.compactMap { name in heads[name].map { (name: name, head: $0) } }
            let readable = others.filter { !$0.head.isUnreadable }
            let members = try await Fleet.Application.Tag.members(readable.map(\.name), at: readable.map(\.head), tested: rows, in: fleet, site: site, renames: renames)
            var packages: [Swift.String: Fleet::Fleet.Sweep.List.Entry] = [:]
            var resolved: [(whole: Swift.Bool, packages: [Fleet::Fleet.Sweep.List.Entry])] = []
            for (index, side) in sides.enumerated() {
                resolved.append(try await Self.packages(of: members + side, keeping: Swift.Set(names), in: "\(work)/change-\(index)"))
            }
            for entry in (resolved.filter(\.whole) + resolved.filter { !$0.whole }).flatMap(\.packages) where packages[entry.name] == nil { packages[entry.name] = entry }
            var entries = Swift.Array(packages.values)
            for (name, head) in others {
                entries.append(try Self.entry(name, at: head.sha, owner: head.owner, role: rows.contains(name) ? .row : .outside))
            }
            var earlier = entries
            var later = entries
            for change in changes {
                let role: Fleet::Fleet.Sweep.List.Role = rows.contains(change.name) ? .row : .outside
                earlier.append(try Self.entry(change.name, at: change.before, owner: change.owner, role: role))
                later.append(try Self.entry(change.name, at: change.after, owner: change.owner, role: role))
            }
            var batch: [Fleet::Fleet.Sweep.Batch.Change] = []
            for change in stated {
                var moves: [Fleet::Fleet.Sweep.Batch.Move] = []
                for each in change { moves.append(try each.move(at: times)) }
                let dependents = change.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion(Self.dependents(of: $1.name, among: nodes)) }
                batch.append(.init(moves: moves, dependents: dependents))
            }
            return (try .init(earlier), try .init(later), try .init(batch))
        }

        private func sides(
            of changes: [Stated],
            tested: Swift.Set<Swift.String>,
            site: Swift.String,
            renames: Fleet::Fleet.Sweep.Renames
        ) async throws(Fleet::Fleet.Error) -> [[Fleet::Fleet.Composition.Member]] {
            var sides: [[Fleet::Fleet.Composition.Member]] = []
            for (commit, commits) in [(before, changes.map(\.before)), (after, changes.map(\.after))] {
                sides.append(
                    try await Fleet.Application.Tag.members(
                        changes.map(\.name),
                        at: zip(commits, changes).map { .init(sha: $0, owner: $1.owner) },
                        tested: tested,
                        in: "\(work)/change-\(commit)",
                        site: site,
                        renames: renames
                    )
                )
            }
            return sides
        }

        private static func entry(
            _ name: Swift.String,
            at commit: Swift.String,
            owner: Swift.String,
            role: Fleet::Fleet.Sweep.List.Role
        ) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.List.Entry {
            guard let sha = Git.Object.ID(rawValue: commit) else { throw .configuration("\"\(commit)\" is no commit of \(name)") }
            return .init(name: owner == Fleet.organization ? name : "\(owner)/\(name)", sha: sha, role: role)
        }
    }

    extension Fleet.Application.Sweep.Change {
        static func packages(
            of members: [Fleet::Fleet.Composition.Member],
            keeping names: Swift.Set<Swift.String>,
            in folder: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (whole: Swift.Bool, packages: [Fleet::Fleet.Sweep.List.Entry]) {
            var kept = members
            while true {
                switch try await Fleet.Application.Tag.resolution(of: kept, in: folder) {
                case .success(let packages): return (kept.count == members.count, packages)

                case .failure(let refusal):
                    guard let fitting = fitting(kept, after: refusal.text, keeping: names) else {
                        throw .process("the packages do not resolve together: \(refusal.text)")
                    }
                    kept = fitting
                }
            }
        }

        static func fitting(
            _ members: [Fleet::Fleet.Composition.Member],
            after text: Swift.String,
            keeping names: Swift.Set<Swift.String>
        ) -> [Fleet::Fleet.Composition.Member]? {
            let undeclared = Fleet::Fleet.Composition.Log.undeclared(in: text)
            let asking = members.map(\.name).filter { name in undeclared.contains { $0.package == "\(name)".lowercased() } }
            guard !asking.isEmpty else { return nil }
            let leaving = Swift.Set((asking + Fleet::Fleet.Composition.dependents(of: Swift.Set(asking), among: members)).map { "\($0)" })
            guard leaving.isDisjoint(with: names) else { return nil }
            print("resolved without \(leaving.sorted().joined(separator: ", ")): \(undeclared.prefix(1).map(\.reason).joined())")
            return members.filter { !leaving.contains("\($0.name)") }
        }

        static func strangers(
            among members: [Fleet::Fleet.Composition.Member],
            at heads: [Swift.String: Fleet.Application.Sweep.Head],
            renamed renames: Fleet::Fleet.Sweep.Renames
        ) -> [Swift.String] {
            let organizations = Swift.Set((Fleet.organizations + heads.values.map(\.owner)).map { $0.lowercased() })
            let held = Swift.Set(heads.map { "\($0.value.owner)/\($0.key)".lowercased() })
            var strangers: Swift.Set<Swift.String> = []
            for member in members {
                for address in member.addresses {
                    guard let slug = Fleet::Fleet.Repository.Slug(remote: address) else { continue }
                    let name = slug.description.lowercased()
                    if organizations.contains(slug.owner.lowercased()), !held.contains(name), renames.present[name] == nil {
                        strangers.insert(name)
                    }
                }
            }
            return strangers.sorted()
        }

        static func dependents(of name: Swift.String, among nodes: [Fleet::Fleet.Composition.Plan.Node]) -> Swift.Set<Swift.String> {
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
            but names: Swift.Set<Swift.String>,
            among nodes: [Fleet::Fleet.Composition.Plan.Node]
        ) -> [Swift.String] {
            let graph = nodes.reduce(into: [Swift.String: [Swift.String]]()) { $0[$1.name] = $1.dependencies + $1.nested }
            var reached = names
            var next = rows + taken
            next += names.compactMap { graph[$0] }.joined()
            while let each = next.popLast() {
                if reached.insert(each).inserted { next += graph[each] ?? [] }
            }
            return reached.subtracting(names).sorted()
        }
    }
#endif
