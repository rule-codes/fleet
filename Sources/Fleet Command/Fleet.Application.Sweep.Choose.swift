#if Command
    package import Command
    import Console
    import File_System
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Choose: Sendable, Command::Command.`Protocol` {
            package var work: Swift.String = "work"
            package var lintID: Swift.String = ""
            package var only: [Swift.String] = []
            package var relint: Swift.Bool = false
            package var unlinted: Swift.Bool = false
            package var checks: Swift.Bool = false
            package var hidden: Swift.Bool = false
            package var places: Swift.Bool = false
            package var narrow: Swift.Bool = false
            package var toolchain: Swift.String = ""
            package var output: Swift.Bool = false
        }
    }

    extension Fleet.Application.Sweep.Choose {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "choose",
                abstract: "Say whether a head moved since the last sweep, and write the shards of the lint it owes.",
                discussion: """
                    The work directory holds heads.json and last.json, the platform's state after the last sweep (an \
                    empty or missing file is no state); graph.json, when it is there, orders and bounds the repositories \
                    to lint. A lint is owed for a repository whose head, or --lint-id (the id of rule's lint rules, from \
                    rule codes sweep lint-id), is not what its last lint read: two commits of rule that lint alike have \
                    the same id, and a state that holds no id owes every lint once. --relint owes every \
                    repository, --only those it names (repeat it), --without-lint none. It writes <work>/lint.json ({"shards": [[names]]}) and prints five lines for a workflow's \
                    outputs: moved=true|false, owed=<count>, started=<when the last sweep started>, record=<its record> and \
                    shards=[1, …]. With --checks it also writes <work>/checks.json, the shards of the two checks \
                    (allocations and validate) of every repository or of those --only names, in shards of at most 6 so that each ends within its time (at most 256, a workflow's matrix), and prints checks=[1, …]. \
                    With --hidden it also writes <work>/hidden.json, the shards of the hidden-dependency counts owed and the key of each \
                    ({"shards": [[names]], "keys": {name: key}}), and prints hidden=[1, …]: a count is owed for a \
                    repository whose head, a dependency's head or --toolchain is not what its last count read, which \
                    the state keeps under hidden, and under hops for the hop count made on the same build; with --only, for those it names. \
                    With --places it also writes <work>/places.json, the shards of the repositories whose places are owed, and prints places=[1, …]: \
                    they are owed where the state's traps is not the package's content with that of all beneath it and the safe reasons \
                    of <work>/reasons.json for both, or its waivers is not the package's own content; with --only, for those it names. With --narrow it prints \
                    narrow=true|false and tested=<names, separated by spaces>: the repositories whose head moved since \
                    the last sweep and every repository that depends on them, directly or not, from graph.json, and those \
                    <work>/owed.txt names; \
                    narrow=false (no state, or no graph) tests the whole fleet. The checks then shard those only. Without \
                    --lint-id it reads the id from <work>/lintid; --only also takes names separated by spaces. With \
                    --output it writes shards, checks, hidden, places (each [] when not asked) and narrow to \
                    GITHUB_OUTPUT, and the names tested to <work>/tested.txt, for a workflow's step. The exit status is 0, or 2 when the work directory could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The sweep's work directory (default: work)."))
                Command::Command.Option(\.lintID, name: .long(.literal("lint-id")), placeholder: "id", help: .init(abstract: "The id of the lint rules the lint runs."))
                Command::Command.Option<Self, Swift.String>.Many(
                    \.only,
                    name: .long(.literal("only")),
                    placeholder: "repository",
                    help: .init(abstract: "Lint this repository only, and others named so. Repeat it.")
                )
                Command::Command.Flag(\.relint, name: .long(.literal("relint")), help: .init(abstract: "Lint every repository, also one whose head was linted."))
                Command::Command.Flag(\.unlinted, name: .long(.literal("without-lint")), help: .init(abstract: "Owe no lint."))
                Command::Command.Flag(\.checks, name: .long(.literal("checks")), help: .init(abstract: "Write the shards of the two checks, allocations and validate."))
                Command::Command.Flag(\.hidden, name: .long(.literal("hidden")), help: .init(abstract: "Write the shards of the hidden-dependency and hop counts owed."))
                Command::Command.Flag(
                    \.places,
                    name: .long(.literal("places")),
                    help: .init(abstract: "Write the shards of the repositories whose places that can crash, or that switch off the check for data races, are owed.")
                )
                Command::Command.Flag(\.narrow, name: .long(.literal("narrow")), help: .init(abstract: "Print the repositories a sweep after a push tests: the moved ones and their dependents."))
                Command::Command.Option(\.toolchain, name: .long(.literal("toolchain")), placeholder: "name", help: .init(abstract: "The toolchain the hop and hidden-dependency counts build with."))
                Command::Command.Flag(\.output, name: .long(.literal("output")), help: .init(abstract: "Write the step's outputs to GITHUB_OUTPUT and the names tested to <work>/tested.txt."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                let lintIDFile = try Fleet.Application.Compose.path("\(work)/lintid")
                if lintID.isEmpty, !unlinted, File.System.Stat.exists(at: lintIDFile) {
                    lintID = Swift.String(try Fleet::Fleet.Composition.text(at: lintIDFile).filter { !$0.isWhitespace })
                }
                guard unlinted || !lintID.isEmpty else { throw .configuration("--lint-id is not given") }
                let only = try Fleet.Application.Sweep.Listing.tested(self.only, in: work)
                var lines: [Swift.String] = []
                let heads = try Fleet.Application.Sweep.heads("\(work)/heads.json").mapValues(\.sha)
                var state: JSON = .null
                do { state = try Fleet.Application.Sweep.read("\(work)/last.json") } catch {}
                let graph = "\(work)/graph.json"
                let nodes =
                    File.System.Stat.exists(at: try Fleet.Application.Compose.path(graph))
                    ? try Fleet.Application.Sweep.graph(graph)
                    : []
                let names = nodes.isEmpty ? heads.keys.sorted() : nodes.map(\.name)
                try Fleet.Application.Sweep.Listing.refuse(self.only, outside: names)
                let choice = Fleet::Fleet.Sweep.Choice(
                    heads: heads,
                    names: unlinted ? [] : names,
                    state: state,
                    identity: lintID,
                    only: only,
                    relint: relint
                )
                try Fleet.Application.Compose.write(choice.json.serialize() + "\n", at: "\(work)/lint.json")
                lines.append("moved=\(choice.moved)")
                lines.append("owed=\(choice.owed.count)")
                lines.append("started=\(Swift.String(state["started"]))")
                lines.append("record=\(Swift.String(state["record"]))")
                lines.append("shards=\(Self.numbers(choice.shards.count))")
                let dependencies = nodes.reduce(into: [:]) { $0[$1.name] = $1.dependencies }
                let tested =
                    narrow && !nodes.isEmpty
                    ? Fleet::Fleet.Sweep.Choice.Tested(heads: heads, names: names, dependencies: dependencies, state: state, owed: try Fleet.Application.Sweep.owed("\(work)/owed.txt")).names
                    : nil
                if narrow {
                    lines.append("narrow=\(tested != nil)")
                    lines.append("tested=\((tested ?? []).joined(separator: " "))")
                }
                if checks {
                    let shards = Fleet::Fleet.Sweep.Choice.checks(names.filter { (only.isEmpty || only.contains($0)) && (tested?.contains($0) ?? true) })
                    let json = JSON.object([("shards", .array(shards.map { .array($0.map(JSON.string)) }))])
                    try Fleet.Application.Compose.write(json.serialize() + "\n", at: "\(work)/checks.json")
                    lines.append("checks=\(Self.numbers(shards.count))")
                }
                if hidden {
                    let owed = Fleet::Fleet.Sweep.Choice.Count(
                        heads: heads,
                        names: names,
                        dependencies: dependencies,
                        state: state,
                        toolchain: toolchain,
                        only: only,
                        under: ["hidden", "hops", "secrets"]
                    )
                    try Fleet.Application.Compose.write(owed.json.serialize() + "\n", at: "\(work)/hidden.json")
                    lines.append("hidden=\(Self.numbers(Fleet::Fleet.Sweep.Choice.shards(owed.owed).count))")
                }
                if places {
                    let heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
                    let measuring = Fleet.Application.Sweep.Measuring(
                        graph: Fleet.Application.Sweep.Checks.nodes(of: nodes),
                        version: "",
                        machine: "",
                        reasons: Fleet.Application.Sweep.Reasons.safe(in: try Fleet.Application.Sweep.Reasons(in: work), of: heads)
                    )
                    let shards = Fleet::Fleet.Sweep.Choice.shards(Self.placed(names, by: measuring, state: state, only: only))
                    let json = JSON.object([("shards", .array(shards.map { .array($0.map(JSON.string)) }))])
                    try Fleet.Application.Compose.write(json.serialize() + "\n", at: "\(work)/places.json")
                    lines.append("places=\(Self.numbers(shards.count))")
                }
                for line in lines { print(line) }
                if output {
                    try write(lines)
                }
            } catch {
                Console.Output.error("rule codes sweep choose: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        static func placed(
            _ names: [Swift.String],
            by measuring: Fleet.Application.Sweep.Measuring,
            state: JSON,
            only: [Swift.String]
        ) -> [Swift.String] {
            names.filter { name in
                guard only.isEmpty else { return only.contains(name) }
                return Fleet.Application.Sweep.Checks.placed.contains { method in
                    guard let subject = measuring.subject(of: name, for: method) else { return true }
                    let measured = subject.measurement(resolved: [:], compiler: "", machine: "", check: "")
                    return Swift.String(state[method.rawValue][name]) != "\(measured.content) \(measured.beneath)"
                }
            }
        }

        static func numbers(_ count: Swift.Int) -> Swift.String {
            count > 0 ? "[\((1...count).map { "\($0)" }.joined(separator: ","))]" : "[]"
        }

        private func write(_ lines: [Swift.String]) throws(Fleet::Fleet.Error) {
            func value(_ key: Swift.String, or other: Swift.String) -> Swift.String {
                lines.first { $0.hasPrefix(key + "=") }.map { Swift.String($0.dropFirst(key.count).dropFirst()) } ?? other
            }
            var outputs: [Swift.String] = []
            for key in ["shards", "checks", "hidden", "places"] {
                outputs.append("\(key)=\(value(key, or: "[]"))")
            }
            let narrow = value("narrow", or: "false")
            outputs.append("narrow=\(narrow)")
            let tested = value("tested", or: "")
            try Fleet.Application.Compose.write(tested + "\n", at: "\(work)/tested.txt")
            print("\(value("owed", or: "0")) repositories to lint")
            if narrow == "true" {
                print("Narrow: tests \(tested.split(separator: " ").count) repositories: \(tested)")
            }
            try Fleet.Application.Sweep.output(outputs)
        }
    }
#endif
