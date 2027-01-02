#if Command
    import Async_Fanout
    package import Command
    import Console
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Reason
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        package struct Fetch: Sendable, Command::Command.`Protocol` {
            package var names: [Swift.String]
            package var heads: Swift.String
            package var into: Swift.String
            package var graph: Swift.String = ""
            package var inventory: Swift.String = ""
            package var roles: Swift.String = ""
            package var reasons: Swift.String = ""

            package init(names: [Swift.String] = [], heads: Swift.String = "work/heads.json", into: Swift.String = "fleet") {
                self.names = names
                self.heads = heads
                self.into = into
            }
        }
    }

    extension Fleet.Application.Sweep.Fetch {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "fetch",
                abstract: "Fetch repositories of the organization at the sweep's heads, one commit deep.",
                discussion: """
                    Each repository named, or every repository --heads names when none is, is fetched at the commit \
                    --heads gives it into <into>/<name>, one commit deep, with a branch main at that commit; 16 at a \
                    time, each in four attempts. A checkout already there is kept. --graph then writes the graph of the \
                    fetched fleet to a file, as rule codes sweep graph prints it. A repository of the fleet that a manifest names \
                    and the heads do not may have been renamed: GitHub is asked for its present name, --heads then keeps the \
                    former name with the head as "former", and every later step reads the manifest as if it named the \
                    present one. --inventory keeps rule.codes' \
                    inventory, read with retries, in a file, and --roles census's roles, so that later jobs read them \
                    from there. --reasons keeps rule.codes' answer with the written reasons of every repository of the heads, asked for once, \
                    with the identity token of the workflow run where it has one: each shard gives that one file to the commands it runs. With list.json beside --heads (a sweep of a list), a package of the fleet that the \
                    list lacks and one of its packages names is refused, for it would be read at main; a repository of the list \
                    that GitHub no longer shows, such as one made private since, is left out of --heads, and what takes it \
                    is not measured. The exit status is 0 when every other repository was fetched, 1 when one was not (each is \
                    named on standard error), 2 when the heads, the inventory, the roles, the reasons or the graph could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.heads,
                    name: .long(.literal("heads")),
                    placeholder: "file",
                    help: .init(abstract: "The sweep's heads, [{\"name\", \"sha\", \"owner\"}], owner \(Fleet.organization) when absent (default: work/heads.json).")
                )
                Command::Command.Option(
                    \.into,
                    name: .long(.literal("into")),
                    placeholder: "directory",
                    help: .init(abstract: "The directory the checkouts go into (default: fleet).")
                )
                Command::Command.Option(\.graph, name: .long(.literal("graph")), placeholder: "file", help: .init(abstract: "Write the graph of the fetched fleet to this file."))
                Command::Command.Option(\.inventory, name: .long(.literal("inventory")), placeholder: "file", help: .init(abstract: "Keep rule.codes' inventory in this file."))
                Command::Command.Option(\.roles, name: .long(.literal("roles")), placeholder: "file", help: .init(abstract: "Keep census's roles in this file."))
                Command::Command.Option(
                    \.reasons,
                    name: .long(.literal("reasons")),
                    placeholder: "file",
                    help: .init(abstract: "Keep the written reasons of every repository of the heads in this file.")
                )
                Command::Command.Positional<Self, Swift.String>.Many(
                    \.names,
                    name: "names",
                    placeholder: "repository",
                    arity: .atLeast(0),
                    help: .init(abstract: "A repository to fetch; none is every repository of the heads.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                let heads = try Fleet.Application.Sweep.heads(self.heads)
                try Fleet.Application.Compose.make(into)
                let names = names.isEmpty ? heads.keys.sorted() : names
                let unfetched = await Fleet.Application.Sweep.fetch(names, heads: heads, into: into)
                let isListed = try Fleet.Application.Sweep.Listing(in: Fleet.Application.Sweep.Heads.directory(of: self.heads)) != nil
                let hidden = isListed ? await Self.hidden(among: unfetched.map(\.name), at: heads) : []
                let failed = unfetched.filter { !hidden.contains($0.name) }
                for failure in failed { Console.Output.error("\(failure.name): \(failure.error)\n") }
                print("fetched \(names.count - unfetched.count) of \(names.count) repositories")
                if !hidden.isEmpty {
                    try Fleet.Application.Compose.write(Self.leaving(hidden, outOf: try Fleet.Application.Sweep.read(self.heads)).serialize() + "\n", at: self.heads)
                    print("left out of the list, for GitHub no longer shows it: \(hidden.sorted().joined(separator: ", "))")
                }
                if failed.isEmpty { try await keep(heads: heads.filter { !hidden.contains($0.key) }) }
                code = failed.isEmpty ? 0 : 1
            } catch {
                Console.Output.error("rule codes sweep fetch: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func keep(heads: [Swift.String: Fleet.Application.Sweep.Head]) async throws(Fleet::Fleet.Error) {
            var inventoryText: Swift.String? = nil
            if !inventory.isEmpty || !graph.isEmpty {
                let text = try await Fleet::Fleet.Inventory.text("")
                if !inventory.isEmpty { try Fleet.Application.Compose.write(text, at: inventory) }
                inventoryText = text
            }
            if !roles.isEmpty {
                try Fleet.Application.Compose.write(try await Fleet::Fleet.Roles.text(""), at: roles)
            }
            if !reasons.isEmpty {
                let slugs = heads.sorted { $0.key < $1.key }.map { Fleet::Fleet.Repository.Slug(owner: $0.value.owner, name: $0.key) }
                let answer = try await Fleet.Application.Reasons.asked(slugs, bearer: try await Fleet.Application.Reasons.bearer())
                let listing = try Fleet::Fleet.Reason.Listing(json: try Fleet::Fleet.Reason.json(parsing: answer))
                let lacking = listing.lacking(slugs)
                guard lacking.isEmpty else { throw .unmeasured("the answer with the reasons leaves out \(lacking.map(\.description).joined(separator: ", "))") }
                try Fleet.Application.Compose.write(answer, at: reasons)
                let unknown = listing.repositories.filter { !$0.isKnown }.map(\.slug.description)
                print("reasons of \(slugs.count) repositories" + (unknown.isEmpty ? "" : "; rule.codes does not know \(unknown.joined(separator: ", "))"))
            }
            guard !graph.isEmpty, let inventoryText else { return }
            let inventory = try Fleet::Fleet.Inventory(Swift.Array(inventoryText.utf8))
            var nodes = try await Fleet.Application.Sweep.Graph.nodes(fleet: into, heads: heads, inventory: inventory)
            let asked = await Self.present(of: Self.strangers(among: nodes, at: heads).keys.sorted(), at: heads)
            for (former, slug) in asked.present.sorted(by: { $0.key < $1.key }) { print("\(former) is now \(slug)") }
            var stated = Self.naming(try Fleet.Application.Sweep.read(self.heads), former: asked.present)
            if !asked.present.isEmpty {
                try Fleet.Application.Compose.write(stated.serialize() + "\n", at: self.heads)
                nodes = try await Fleet.Application.Sweep.Graph.nodes(fleet: into, heads: try Fleet.Application.Sweep.heads(self.heads), inventory: inventory)
            }
            let strangers = Self.strangers(among: nodes, at: heads)
            let beyond = Self.takers(of: asked.refused, in: strangers, among: nodes)
            if !beyond.isEmpty {
                stated = Self.marking(stated, unreadable: beyond)
                try Fleet.Application.Compose.write(stated.serialize() + "\n", at: self.heads)
                print("not measured here, for each takes \(Fleet::Fleet.Sweep.Outage.unreadable): \(beyond.sorted().joined(separator: ", "))")
            }
            let others = Swift.Set(strangers.filter { !asked.refused.contains($0.key) }.values.joined()).sorted()
            if !others.isEmpty {
                print("::warning::a repository of the fleet that the heads do not hold is taken by \(others.joined(separator: ", "))")
            }
            if let strangers = try Fleet.Application.Sweep.Listing(in: Fleet.Application.Sweep.Heads.directory(of: self.heads))?.strangers(among: nodes.filter { !beyond.contains($0.name) }),
                !strangers.isEmpty
            {
                throw .configuration("the list does not hold every package of the fleet that its packages take: \(strangers.joined(separator: "; "))")
            }
            try Fleet.Application.Compose.write(JSON.array(nodes.map(\.json)).serialize() + "\n", at: graph)
            print("graph of \(nodes.count) repositories")
        }
    }

    extension Fleet.Application.Sweep.Fetch {
        static func strangers(
            among nodes: [Fleet::Fleet.Composition.Plan.Node],
            at heads: [Swift.String: Fleet.Application.Sweep.Head]
        ) -> [Swift.String: [Swift.String]] {
            let organizations = Swift.Set((Fleet.organizations + heads.values.map(\.owner)).map { $0.lowercased() })
            var takers: [Swift.String: [Swift.String]] = [:]
            for node in nodes {
                for repository in node.outside where organizations.contains(Swift.String(repository.prefix { $0 != "/" })) {
                    takers[repository, default: []].append(node.name)
                }
            }
            return takers
        }

        static let trailer = "\n%{url_effective}"

        static func present(
            of former: [Swift.String],
            at heads: [Swift.String: Fleet.Application.Sweep.Head],
            asking: @escaping @Sendable (Swift.String) async -> Answer = Self.answer
        ) async -> (present: [Swift.String: Fleet::Fleet.Repository.Slug], refused: Swift.Set<Swift.String>) {
            let answers: [Answer] = await Async.Fanout(jobs: 8).map(former) { await asking($0) }
            var present: [Swift.String: Fleet::Fleet.Repository.Slug] = [:]
            var refused: Swift.Set<Swift.String> = []
            for (name, answer) in zip(former, answers) {
                if answer == .refused { refused.insert(name) }
                guard case .address(let address) = answer, let range = address.firstRange(of: "github.com/"),
                    let slug = Fleet::Fleet.Repository.Slug(address[range.upperBound...]),
                    slug.description.lowercased() != name, heads[slug.name]?.owner == slug.owner
                else { continue }
                present[name] = slug
            }
            return (present, refused)
        }

        static func answer(for repository: Swift.String) async -> Answer {
            let location = "https://github.com/\(repository)"
            do throws(Fleet::Fleet.Error) {
                let page = try await Fleet::Fleet.Inventory.retrying("a repository", from: location, option: "") { () async throws(Fleet::Fleet.Error) in
                    try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in try Fleet::Fleet.Inventory.attempt(location, writing: trailer) }
                }
                return page.split(separator: "\n").last.map { .address(Swift.String($0)) } ?? .lost
            } catch {
                return "\(error)".contains("returned error: 404") ? .refused : .lost
            }
        }

        static func hidden(
            among names: [Swift.String],
            at heads: [Swift.String: Fleet.Application.Sweep.Head],
            asking: @escaping @Sendable (Swift.String) async -> Answer = Self.answer
        ) async -> Swift.Set<Swift.String> {
            let held = names.filter { heads[$0] != nil }
            let answers: [Answer] = await Async.Fanout(jobs: 8).map(held.compactMap { name in heads[name].map { "\($0.owner)/\(name)" } }) { await asking($0) }
            return Swift.Set(zip(held, answers).filter { $0.1 == .refused }.map(\.0))
        }

        static func leaving(_ names: Swift.Set<Swift.String>, outOf heads: JSON) -> JSON {
            heads.array.map { rows in .array(rows.filter { !names.contains(Swift.String($0["name"])) }) } ?? heads
        }

        static func takers(
            of refused: Swift.Set<Swift.String>,
            in strangers: [Swift.String: [Swift.String]],
            among nodes: [Fleet::Fleet.Composition.Plan.Node]
        ) -> Swift.Set<Swift.String> {
            var takers: Swift.Set<Swift.String> = []
            var next = strangers.filter { refused.contains($0.key) }.flatMap(\.value)
            while let name = next.popLast() {
                guard takers.insert(name).inserted else { continue }
                next += nodes.filter { $0.dependencies.contains(name) || $0.nested.contains(name) }.map(\.name)
            }
            return takers
        }

        static func marking(_ heads: JSON, unreadable names: Swift.Set<Swift.String>) -> JSON {
            adding(to: heads) { head in names.contains(Swift.String(head["name"])) ? ("unreadable", .bool(true)) : nil }
        }

        static func naming(_ heads: JSON, former: [Swift.String: Fleet::Fleet.Repository.Slug]) -> JSON {
            let names = Swift.Dictionary(grouping: former.keys.sorted()) { former[$0] }
            return adding(to: heads) { head in
                names[.init(owner: Swift.String(head["owner"]), name: Swift.String(head["name"]))].map { ("former", .array($0.map { .string($0) })) }
            }
        }

        private static func adding(to heads: JSON, _ member: (JSON) -> (Swift.String, JSON)?) -> JSON {
            guard let rows = heads.array else { return heads }
            return .array(
                rows.map { head in
                    guard let members = head.object, let added = member(head) else { return head }
                    return .object(members.map { ($0.key, $0.value) } + [added])
                }
            )
        }
    }
#endif
