#if Command
    package import Command
    import Console
    import JSON
    import Kernel
    import Process
    import Process_Current
    package import Fleet

    extension Fleet.Application.Sweep {
        package struct Heads: Sendable, Command::Command.`Protocol` {
            package var into: Swift.String
            package var at: Swift.String
            package var only: Swift.String?
            package var held: Swift.String
            package var output: Swift.Bool = false
            package var forks: Swift.Bool = false
            package var pins: [Swift.String] = []
            package var list: Swift.String = ""
            package var during: [Swift.String] = []

            package init(into: Swift.String = "work/heads.json", at: Swift.String = "", held: Swift.String = "") {
                self.into = into
                self.at = at
                self.held = held
            }
        }
    }

    extension Fleet.Application.Sweep.Heads {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "heads",
                abstract: "Write the head of main of every public repository of \(Fleet.organization), \(Fleet.interfaces) and \(Fleet.products).",
                discussion: """
                    The file is [{"name", "owner", "sha"}], sorted by name, with no archived repository, no repository \
                    without a head, and no .github repository of an organization other than \(Fleet.organization). --at names heads \
                    in place of the pushed ones, as name@commit separated by spaces; with --only, the repositories a \
                    sweep is asked for, a head named by --at while --only is empty is refused; the pushed head \
                    of a fork is kept beside it as "main". --list names a list of commits by its digest: \
                    the file then holds the commits of lists/<digest>.json on the branch sweeps of GITHUB_REPOSITORY (rule codes sweep list \
                    puts it there) and no head of main, the list goes to list.json beside it, and the results kept for lists \
                    (listed/) to listed-<kind>.jsonl. --forks reads \(Fleet.forks) too: a sweep \
                    builds the forks, the harness, which pushes what it changes, does not. --held is what a census answers when \
                    asked what it holds; with it, the organizations read are those the answer names under "owners", when \
                    it names any. --while "<repository> <commit>" gives the heads as they stood at the last moment that commit \
                    was the head of its repository, or, given more than once, all of them were: an old commit is then \
                    measured among the packages it stood among, not among later ones that no longer fit it. A repository \
                    without a commit at that moment is left out; where each commit still is the head, the heads are the \
                    pushed ones. --output writes started=<now, UTC> to \
                    GITHUB_OUTPUT, and for each --pin name the pushed head of that repository as name=<commit>; \
                    --pin name=commit writes that commit in its place, and an empty commit is the pushed head. The exit status \
                    is 0 when the file is written, 1 when a page of GitHub's answer was lost (fewer repositories were read \
                    than the organizations count), and 2 when GitHub could not be read. It reads GitHub through gh, with \
                    GH_TOKEN.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.into,
                    name: .long(.literal("into")),
                    placeholder: "file",
                    help: .init(abstract: "The file to write (default: work/heads.json).")
                )
                Command::Command.Option(
                    \.at,
                    name: .long(.literal("at")),
                    placeholder: "name@commit ...",
                    help: .init(abstract: "Heads in place of the pushed ones, separated by spaces.")
                )
                Command::Command.Option(
                    \.only,
                    name: .long(.literal("only")),
                    placeholder: "name ...",
                    help: .init(abstract: "The repositories the sweep is asked for, separated by spaces.")
                )
                Command::Command.Option(
                    \.list,
                    name: .long(.literal("list")),
                    placeholder: "digest",
                    help: .init(abstract: "Take the commits of this list in place of the pushed heads.")
                )
                Command::Command.Option(
                    \.held,
                    name: .long(.literal("held")),
                    placeholder: "file",
                    help: .init(abstract: "What a census holds: read the organizations it names, \(Fleet.forks) among them.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.during,
                    name: .long(.literal("while")),
                    placeholder: "commit",
                    help: .init(abstract: "The heads as they stood while this commit, \"<repository> <commit>\", was one of them. Repeat it.")
                )
                Command::Command.Flag(\.forks, name: .long(.literal("forks")), help: .init(abstract: "Read the public repositories of \(Fleet.forks) too."))
                Command::Command.Flag(\.output, name: .long(.literal("output")), help: .init(abstract: "Write started=<now> and the pinned heads to GITHUB_OUTPUT."))
                Command::Command.Option<Self, Swift.String>.Many(
                    \.pins,
                    name: .long(.literal("pin")),
                    placeholder: "name[=commit]",
                    help: .init(abstract: "With --output, write name=<its pushed head, or the commit given>. Repeat it.")
                )
            }
        }

        package static var organizations: [Swift.String] { Fleet.Instance.stated([Fleet.organization, Fleet.interfaces, Fleet.products]) }

        static func organizations(_ named: [Swift.String], forks: Swift.Bool) -> [Swift.String] {
            forks && !named.contains(Fleet.forks) ? named + [Fleet.forks] : named
        }

        static func organizations(held: JSON) -> [Swift.String] {
            let owners = (held["owners"].array ?? []).map { Swift.String($0) }.filter { !$0.isEmpty }
            return owners.isEmpty ? organizations : owners
        }

        package static let query = """
            query($org: String!, $endCursor: String) { organization(login: $org) { \
            repositories(first: 100, after: $endCursor, privacy: PUBLIC, isArchived: false) { \
            pageInfo { hasNextPage endCursor } nodes { name description defaultBranchRef { target { oid } } } } } }
            """

        static let past = """
            query($org: String!, $endCursor: String, $until: GitTimestamp!) { organization(login: $org) { \
            repositories(first: 100, after: $endCursor, privacy: PUBLIC, isArchived: false) { \
            pageInfo { hasNextPage endCursor } nodes { name description defaultBranchRef { target { \
            ... on Commit { history(first: 1, until: $until) { nodes { oid } } } } } } } } }
            """

        package static let count = "query($org: String!) { organization(login: $org) { repositories(privacy: PUBLIC, isArchived: false) { totalCount } } }"

        static func entries(lines: [JSON], organization: Swift.String) -> [Entry] {
            lines.compactMap { node in
                let name = Swift.String(node["name"])
                let sha = Swift.String(node["sha"])
                guard !name.isEmpty, !sha.isEmpty else { return nil }
                guard organization == Fleet.organization || name != ".github" else { return nil }
                return Entry(name: name, owner: organization, sha: sha, description: Swift.String(node["description"]))
            }
        }

        package static func text(_ entries: [Entry]) -> Swift.String {
            let rows = entries.sorted { ($0.name, $0.owner) < ($1.name, $1.owner) }.map {
                let line = "{\"name\":\"\($0.name)\",\"owner\":\"\($0.owner)\",\"sha\":\"\($0.sha)\"" + ($0.main.map { ",\"main\":\"\($0)\"" } ?? "")
                return $0.description.isEmpty ? line + "}" : line + ",\"description\":\(Self.quoted($0.description))}"
            }
            return "[" + rows.joined(separator: ",") + "]\n"
        }

        static func quoted(_ text: Swift.String) -> Swift.String {
            var quoted = "\""
            for character in text.unicodeScalars {
                switch character {
                case "\"": quoted += "\\\""
                case "\\": quoted += "\\\\"
                case "\n": quoted += "\\n"
                case "\r": quoted += "\\r"
                case "\t": quoted += "\\t"

                default:
                    if character.value < 0x20 {
                        quoted += (character.value < 0x10 ? "\\u000" : "\\u00") + Swift.String(character.value, radix: 16)
                    } else {
                        quoted.unicodeScalars.append(character)
                    }
                }
            }
            return quoted + "\""
        }

        package static func entries(_ entries: [Entry], at: Swift.String) -> [Entry] {
            var asked: [Swift.String: Swift.String] = [:]
            for pair in at.split(separator: " ") where pair.contains("@") {
                let name = pair.prefix { $0 != "@" }
                asked[name.lowercased()] = Swift.String(pair.dropFirst(name.count).dropFirst())
            }
            return entries.map { entry in
                asked[entry.name.lowercased()].map { sha in
                    let main = entry.owner == Fleet.forks ? entry.sha : nil
                    return Entry(name: entry.name, owner: entry.owner, sha: sha, description: entry.description, main: main)
                } ?? entry
            }
        }

        static func check(_ only: [Swift.String], among names: [Swift.String]) throws(Fleet::Fleet.Error) {
            let held = Swift.Set(names)
            let unknown = only.filter { !held.contains($0) }
            guard !unknown.isEmpty else { return }
            let spelled = Swift.Dictionary(names.map { ($0.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
            let meant = unknown.compactMap { name in spelled[name.lowercased()].map { "\(name) (it is \($0))" } }
            guard meant.isEmpty else { throw .configuration("--only spells a repository otherwise: \(meant.joined(separator: ", "))") }
            guard unknown.count < only.count else {
                throw .configuration("--only names no public repository: \(unknown.joined(separator: ", "))")
            }
            print("--only also names \(unknown.joined(separator: ", ")), which is no public repository")
        }

        package static func complete(read: Swift.Int, total: Swift.Int) -> Swift.Bool {
            total <= 5 || read >= total - 5
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                if let only, only.isEmpty, !at.isEmpty { throw .configuration("--at needs --only: name the same repositories there") }
                if !list.isEmpty, !during.isEmpty { throw .configuration("--list and --while do not go together") }
                var entries: [Fleet.Application.Sweep.Heads.Entry] = []
                var total = 0
                var read = 0
                let named = held.isEmpty ? Self.organizations : Self.organizations(held: try Fleet.Application.Sweep.read(held))
                let organizations = list.isEmpty ? Self.organizations(named, forks: forks) : []
                if !list.isEmpty { entries = try await listed() }
                if list.isEmpty { (entries, read, total) = try await Self.stood(organizations) }
                if let moment = try await Self.moment(of: during, among: entries), let text = Fleet.Application.Sweep.Claim.text(Swift.Int(moment.seconds)) {
                    (entries, read, total) = try await Self.stood(organizations, at: text)
                    print("the heads as they stood at \(text)")
                }
                if list.isEmpty { try Self.check(Fleet.Application.Sweep.Part.names([only ?? ""]), among: entries.map(\.name)) }
                try Fleet.Application.Compose.make(Self.directory(of: into))
                try Fleet.Application.Compose.write(Self.text(Self.entries(entries, at: at)), at: into)
                print("\(entries.count) public repositories")
                for pair in at.split(separator: " ") { print(pair.split(separator: "@", maxSplits: 1).joined(separator: " at ")) }
                if output {
                    let started = Fleet.Application.Sweep.Claim.text(Swift.Int(Time.Instant.realtime().seconds)).map { "started=\($0)" }
                    let pinned = try Self.pinned(pins, entries: list.isEmpty ? entries : try await tools())
                    for (name, sha) in pinned { print("\(name) at \(sha)") }
                    try Fleet.Application.Sweep.output([started].compactMap(\.self) + pinned.map { "\($0.name)=\($0.sha)" })
                }
                code = Self.complete(read: read, total: total) ? 0 : 1
                if code == 1 { Console.Output.error("read \(read) of \(total) repositories\n") }
            } catch {
                Console.Output.error("rule codes sweep heads: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private static func stood(
            _ organizations: [Swift.String],
            at moment: Swift.String? = nil
        ) async throws(Fleet::Fleet.Error) -> (entries: [Entry], read: Swift.Int, total: Swift.Int) {
            var entries: [Entry] = []
            var read = 0
            var total = 0
            let asked = moment.map { ["-f", "until=\($0)", "-f", "query=\(past)"] } ?? ["-f", "query=\(query)"]
            let commit = moment == nil ? "oid" : "history.nodes[0].oid"
            for organization in organizations {
                let nodes = try await gh(
                    ["api", "graphql", "--paginate", "-f", "org=\(organization)"] + asked
                        + ["--jq", ".data.organization.repositories.nodes[] | {name, description, sha: (.defaultBranchRef.target.\(commit) // \"\")}"]
                )
                let lines = try parse(nodes)
                read &+= lines.count
                entries += Self.entries(lines: lines, organization: organization)
                let counted = try await gh([
                    "api", "graphql", "-f", "org=\(organization)", "-f", "query=\(count)",
                    "--jq", ".data.organization.repositories.totalCount",
                ])
                let sum = total.addingReportingOverflow(counted.split(separator: "\n").first.flatMap { Swift.Int($0) } ?? 0)
                total = sum.overflow ? .max : sum.partialValue
            }
            return (entries, read, total)
        }

        package static func pinned(_ pins: [Swift.String], entries: [Entry]) throws(Fleet::Fleet.Error) -> [(name: Swift.String, sha: Swift.String)] {
            let pushed = Swift.Dictionary(entries.map { ($0.name, $0.sha) }, uniquingKeysWith: { first, _ in first })
            return try pins.map { pin throws(Fleet::Fleet.Error) in
                let name = Swift.String(pin.prefix { $0 != "=" })
                let stated = Swift.String(pin.dropFirst(name.count).dropFirst())
                guard stated.isEmpty else { return (name, stated) }
                guard let sha = pushed[name] else {
                    throw .configuration("--pin \(name): no public repository has that name")
                }
                return (name, sha)
            }
        }

        static func directory(of file: Swift.String) -> Swift.String {
            guard let slash = file.lastIndex(of: "/") else { return "." }
            return Swift.String(file[..<slash])
        }

        static func parse(_ text: Swift.String) throws(Fleet::Fleet.Error) -> [JSON] {
            var lines: [JSON] = []
            for line in text.split(separator: "\n") where !line.isEmpty {
                do throws(JSON.Error) {
                    lines.append(try JSON.parse(Swift.String(line)))
                } catch {
                    throw .configuration("a line of gh's answer is not JSON: \(error)")
                }
            }
            return lines
        }

        static func gh(_ arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String {
            let run = try await Fleet.Application.Sweep.Lint.run(["gh"] + arguments)
            guard run.code == 0 else { throw .process("gh failed: \(run.err)") }
            return run.out
        }
    }
#endif
