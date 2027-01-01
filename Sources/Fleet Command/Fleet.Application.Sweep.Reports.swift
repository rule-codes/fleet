#if Command
    package import Command
    import Console
    import Environment
    import File_System
    import Git
    import JSON
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Readme
    import Fleet_Standard
    import Fleet_Reason
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        // UNFROZEN: the command will gain options.
        @Memberwise
        package struct Reports: Sendable, Command::Command.`Protocol` {
            package var shard: Swift.Int = 1
            package var work: Swift.String = "work"
            package var rule: Swift.String = ""
            package var census: Swift.String = ""
            package var run: Swift.String = ""
            package var deadline: Swift.Int = 18000
            package var container: Swift.String = ""
            package var tests: Swift.String = ""
            package var seccomp: Swift.String = ""
            package var image: Swift.String = ""
            package var full: Swift.Bool = false
        }
    }

    extension Fleet.Application.Sweep.Reports {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "reports",
                abstract: "Run the checks interface, readme, coverage, laws, conformances and standard of the repositories of one shard at the sweep's heads.",
                discussion: """
                    The work directory holds checks.json ({"shards": [[names]]}, which `rule codes sweep choose \
                    --checks` writes) and heads.json (rule-codes/Issues#134). Each repository of the shard is fetched \
                    into <work>/reportfleet, its dependencies are taken at their commits of heads.json (fetched into \
                    <work>/reportpinned and given to SwiftPM as mirrors), and six commands run in it, census \
                    interface with --census, rule codes readme --check --json against the interface census just read \
                    (against the record rule.codes holds where it could not be read), rule codes coverage --json, \
                    rule codes laws --built --json on the record coverage made, \
                    rule codes conformances --json (with the written reasons of <work>/reasons.json when the work holds it) and rule codes standard --json, each for at most 30 minutes, but census interface and \
                    conformances for what is left until --deadline, from 30 minutes to two hours; the last four with one build directory for the shard at \
                    <work>/reportbuild. The last runs only for a repository whose tests name a clause, with <work>/inventory.json when the work holds it; any other is empty. Nor does it run where \
                    Package.swift, Sources, Tests, what the inventory says is left out, the compiler and the check's revision are those of the line that <work>/last.json, \
                    the platform's state, keeps under standard: that line counts again at the new head. With --full it runs all the same. It writes one line for each repository to \
                    <work>/interface-<shard>.jsonl, <work>/readme-<shard>.jsonl, <work>/coverage-<shard>.jsonl, \
                    <work>/laws-<shard>.jsonl, <work>/conformances-<shard>.jsonl and <work>/standard-<shard>.jsonl, \
                    in the shape census record reads, each with the key of what it was measured on (none without a \
                    graph.json that names the repository), and each command's output to <work>/reportlogs. A README that is not \
                    the generated one, and holds no text of a person that the generator would lose, is made anew as \
                    <work>/readmes/<name>.md, which `rule codes sweep readmes` commits to its repository. One that holds such text \
                    gets only its licence line renewed, as <work>/readmes/licence/<name>.md, where the generator wrote that line. With --census and \
                    --run, it also writes what census post sends: the interface to <work>/reports/interface/<name>.json \
                    and, with census report, the coverage and conformance records to <work>/reports/coverage and \
                    <work>/reports/conformances. A repository with a version tag census does not hold yet, by the readiness on \
                    rule.codes, is also read at its latest one, into <work>/reports/interface/<name>.tag.json: census \
                    compares each later head with it. A tag that could not be read is named in the output and read \
                    again by the next sweep. With --tests, the repositories it names and those below them in \
                    <work>/graph.json also get rule codes test --required --json, on the build coverage made (none when \
                    the coverage is notrun), and with --census and --run its record in <work>/reports/tests; it changes \
                    no line and no exit status. A repository it reaches after --deadline seconds is notrun. With --container, the shard runs in that Docker \
                    image (with the libraries the checks build against and PostgreSQL's client programs, which the tests of a database run) at the same paths, and what it writes belongs to the \
                    user that runs the command; when a POSTGRES_HOST, _PORT, _USER, _PASSWORD or _DB variable is set, the \
                    container gets it and the host's network, so the tests reach that server. With --seccomp, the container has that \
                    profile, as the parts of a sweep have it, so that the io_uring tests run and coverage counts what they \
                    run. The exit \
                    status is 0 when the lines are written, 2 when the work directory could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The sweep's work directory (default: work)."))
                Command::Command.Option(\.rule, name: .long(.literal("rule")), placeholder: "file", help: .init(abstract: "The rule program the checks run as (default: this program)."))
                Command::Command.Option(
                    \.census,
                    name: .long(.literal("census")),
                    placeholder: "file",
                    help: .init(abstract: "The census program that reads the interface and writes the records; without it the interface is notrun.")
                )
                Command::Command.Option(\.run, name: .long(.literal("run")), placeholder: "address", help: .init(abstract: "The address of the workflow run, for the records."))
                Command::Command.Option(\.deadline, name: .long(.literal("deadline")), placeholder: "seconds", help: .init(abstract: "The seconds the shard may take (default: 18000)."))
                Command::Command.Option(
                    \.container,
                    name: .long(.literal("container")),
                    placeholder: "image",
                    help: .init(abstract: "On Linux, run in this Docker image, with the working folder at its own path (default: here).")
                )
                Command::Command.Option(
                    \.seccomp,
                    name: .long(.literal("seccomp")),
                    placeholder: "file",
                    help: .init(abstract: "With --container, the seccomp profile of the container (default: Docker's).")
                )
                Command::Command.Option(
                    \.image,
                    name: .long(.literal("image")),
                    placeholder: "name",
                    help: .init(abstract: "The image or machine the shard runs on, for the key of each line (default: with --container, its image by digest).")
                )
                Command::Command.Option(
                    \.tests,
                    name: .long(.literal("tests")),
                    placeholder: "names",
                    help: .init(abstract: "Count the tests of these repositories (separated by spaces) and of those below them.")
                )
                Command::Command.Flag(\.full, name: .long(.literal("full")), help: .init(abstract: "Reuse no line of the check standard."))
                Command::Command.Positional<Self, Swift.Int>(\.shard, name: "shard", placeholder: "shard", help: .init(abstract: "The shard, counted from 1."))
            }
        }

        package func contained(environment: [Swift.String]) -> Fleet.Application.Sweep.Container {
            .init(
                image: container,
                seccomp: seccomp,
                packages: Fleet.Application.Sweep.Container.reports,
                postgres: Fleet.Application.Sweep.Database.version,
                environment: environment
            )
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                if !container.isEmpty {
                    let container = contained(environment: Fleet.Application.Sweep.Container.passed { Environment.read($0) != nil })
                    Process.Exit.normal(try await container.run(CommandLine.arguments))
                }
                try await report()
            } catch {
                Console.Output.error("rule codes sweep reports: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        private func report() async throws(Fleet::Fleet.Error) {
            let work = try Fleet.Application.Sweep.Part.absolute(self.work)
            let shards = try Fleet.Application.Sweep.read("\(work)/checks.json")["shards"].array ?? []
            guard shard >= 1, let names = shards.dropFirst(shard - 1).first?.array?.map({ Swift.String($0) }) else {
                throw .configuration("checks.json has no shard \(shard)")
            }
            let heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
            let fleet = "\(work)/reportfleet"
            let logs = "\(work)/reportlogs"
            let build = "\(work)/reportbuild"
            let records = "\(work)/reports"
            let readmes = "\(work)/readmes"
            for folder in [fleet, logs, "\(readmes)/licence", "\(records)/interface", "\(records)/coverage", "\(records)/conformances", "\(records)/tests"] {
                try Fleet.Application.Compose.make(folder)
            }
            let rule = rule.isEmpty ? CommandLine.arguments.prefix(1).joined() : rule
            let census = census.isEmpty ? "" : try Fleet.Application.Conformances.absolute(self.census)
            let files = (
                interface: "\(work)/interface-\(shard).jsonl",
                readme: "\(work)/readme-\(shard).jsonl",
                coverage: "\(work)/coverage-\(shard).jsonl",
                laws: "\(work)/laws-\(shard).jsonl",
                conformances: "\(work)/conformances-\(shard).jsonl",
                standard: "\(work)/standard-\(shard).jsonl"
            )
            var written = (interface: "", readme: "", coverage: "", laws: "", conformances: "", standard: "")
            let last = full ? JSON.null : try Self.last(in: work)
            let stated = "\(work)/inventory.json"
            let inventory = File(try Fleet.Application.Compose.path(stated)).stat.isFile ? stated : ""
            let counted = Self.counted(tests, work: work)
            var graph: [Fleet::Fleet.Composition.Plan.Node] = []
            do throws(Fleet::Fleet.Error) {
                graph = try Fleet.Application.Sweep.graph("\(work)/graph.json")
            } catch {
                Console.Output.error("rule codes sweep reports: nothing beneath a package is pinned: \(error)\n")
            }
            var pinned = Fleet.Application.Sweep.Pinned(
                heads: heads,
                graph: Fleet.Application.Sweep.Checks.nodes(of: graph),
                directory: "\(work)/reportpinned"
            )
            let listing = try Fleet.Application.Sweep.Listing(in: work)
            pinned.versions = listing?.list.resolved
            let tags = census.isEmpty || run.isEmpty || listing != nil ? [:] : await Self.held()
            let started = Swift.ContinuousClock.now
            let end = started + .seconds(deadline)
            let version = try await Fleet.Application.Sweep.step(["swift", "--version"], until: end)
            let measuring = Fleet.Application.Sweep.Measuring(graph: pinned.graph, version: version.out + version.err, machine: image)
            let checks = Self.methods.map { (kind: "\($0)", check: Fleet.Application.Sweep.Measuring.check($0, [Fleet.Application.Compose.platformName])) }
            let reasons = try Fleet.Application.Sweep.Reasons(in: work)
            func keyed(_ name: Swift.String, _ head: Fleet.Application.Sweep.Head) -> [(kind: Swift.String, check: Swift.String)] {
                checks.map { each in
                    guard each.kind == "\(Fleet::Fleet.Sweep.Method.conformances)" else { return each }
                    let slug = Fleet::Fleet.Repository.Slug(owner: head.owner, name: name)
                    return (each.kind, Fleet.Application.Sweep.Reasons.check(each.check, reading: Fleet::Fleet.Reason.Claim.conformances, of: slug, in: reasons))
                }
            }
            let listed = try Fleet.Application.Sweep.Listing.Shard(in: work, id: "reports-\(shard)", measuring: measuring, kinds: checks.map(\.kind))
            for name in names {
                let head = heads[name] ?? .init(sha: "")
                let commit = try head.commit(of: name)
                let lines: Lines
                if let kept = try listed?.lines(of: name, owner: head.owner, checks: keyed(name, head)) {
                    lines = try Self.lines(kept.map { $0.reused(at: commit) })
                } else if Swift.ContinuousClock.now >= end {
                    lines = Self.notrun(name, owner: head.owner, sha: commit, detail: Fleet.Application.Sweep.Checks.late, measuring: measuring)
                } else {
                    lines = try await measure(
                        name,
                        head: head,
                        counting: counted.contains(name),
                        rule: rule,
                        census: census,
                        fleet: fleet,
                        pinned: pinned,
                        measuring: measuring,
                        last: last[name],
                        inventory: inventory,
                        reasons: reasons,
                        logs: logs,
                        build: build,
                        records: records,
                        readmes: readmes,
                        until: end
                    )
                    for (each, line) in zip(keyed(name, head), try Self.json(lines)) { try listed?.keep(line, as: each.kind, of: name, owner: head.owner, check: each.check) }
                    if !census.isEmpty, !run.isEmpty, listed == nil, !head.isUnreadable {
                        do throws(Fleet::Fleet.Error) {
                            try await tagged(name, owner: head.owner, held: tags["\(head.owner)/\(name)".lowercased()], census: census, fleet: fleet, logs: logs, records: records, until: end)
                        } catch {
                            print("\(name): the interface at its version tag is not read: \(error)")
                        }
                    }
                }
                written.interface += try lines.interface.written().serialize() + "\n"
                written.readme += try lines.readme.written().serialize() + "\n"
                written.coverage += try lines.coverage.written().serialize() + "\n"
                written.laws += try lines.laws.written().serialize() + "\n"
                written.conformances += try lines.conformances.written().serialize() + "\n"
                written.standard += try lines.standard.written().serialize() + "\n"
                try Fleet.Application.Compose.write(written.interface, at: files.interface)
                try Fleet.Application.Compose.write(written.readme, at: files.readme)
                try Fleet.Application.Compose.write(written.coverage, at: files.coverage)
                try Fleet.Application.Compose.write(written.laws, at: files.laws)
                try Fleet.Application.Compose.write(written.conformances, at: files.conformances)
                try Fleet.Application.Compose.write(written.standard, at: files.standard)
                print(
                    "\(name): interface \(lines.interface.state), readme \(lines.readme.check.state), coverage \(lines.coverage.state) (\(lines.coverage.detail)), laws \(lines.laws.state) (\(lines.laws.detail)), conformances \(lines.conformances.state) (\(lines.conformances.detail)), standard \(lines.standard.state) (\(lines.standard.detail))"
                )
            }
            print("shard \(shard): \(names.count) repositories in \((Swift.ContinuousClock.now - started).components.seconds) s")
        }

        private func measure(
            _ name: Swift.String,
            head: Fleet.Application.Sweep.Head,
            counting: Swift.Bool,
            rule: Swift.String,
            census: Swift.String,
            fleet: Swift.String,
            pinned: Fleet.Application.Sweep.Pinned,
            measuring: Fleet.Application.Sweep.Measuring,
            last: JSON,
            inventory: Swift.String,
            reasons: Fleet.Application.Sweep.Reasons?,
            logs: Swift.String,
            build: Swift.String,
            records: Swift.String,
            readmes: Swift.String,
            until end: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) -> Lines {
            let commit = try head.commit(of: name)
            let root = "\(fleet)/\(name)"
            defer { Fleet.Application.Sweep.remove(root) }
            var missed = "not fetched"
            do throws(Fleet::Fleet.Error) {
                try await Fleet.Application.Sweep.fetch(name, at: head, into: fleet)
                missed = "a dependency could not be fetched at the sweep's head"
                if !head.isUnreadable { try await pinned.pin(root, to: [name]) }
            } catch {
                try Fleet.Application.Compose.write("\(error)\n", at: "\(logs)/\(name).fetch.txt")
                return Self.notrun(name, owner: head.owner, sha: commit, detail: missed, measuring: measuring)
            }
            let repository = "\(head.owner)/\(name)"
            var interface: Sweep::Sweep.Check
            let record = "\(records)/interface/\(name).json"
            if head.isUnreadable {
                interface = Fleet::Fleet.Sweep.Reports.notrun(name: name, owner: head.owner, sha: commit, detail: Fleet::Fleet.Sweep.Outage.beyond)
            } else if census.isEmpty {
                interface = Fleet::Fleet.Sweep.Reports.notrun(name: name, owner: head.owner, sha: commit, detail: "no census program was given")
            } else {
                let read = try await Self.run(
                    [census, "interface", "--repository", repository, "--run", run, "--platform", "linux", "--out", record, root],
                    in: root,
                    timeout: Self.bounded(left: end - Swift.ContinuousClock.now)
                )
                try Fleet.Application.Compose.write(read.err, at: "\(logs)/\(name).interface.txt")
                interface = Fleet::Fleet.Sweep.Reports.interface(name: name, owner: head.owner, sha: commit, status: read.code, error: read.err)
            }
            let checked = try await Self.run(
                Fleet::Fleet.Sweep.Reports.readme(rule: rule, repository: .init(owner: head.owner, name: name), interface: interface.state == .green ? record : nil),
                in: root
            )
            try Fleet.Application.Compose.write(checked.out + checked.err, at: "\(logs)/\(name).readme.txt")
            var readme = Fleet::Fleet.Sweep.Checks.readme(name: name, owner: head.owner, sha: commit, status: checked.code, output: checked.out, error: checked.err)
            readme = Fleet::Fleet.Sweep.Reports.readme(readme, read: interface.state)
            let file = try Fleet.Application.Compose.path("\(root)/README.md")
            if Fleet::Fleet.Sweep.Reports.writes(readme, output: checked.out) {
                let written = try await Self.run(
                    Fleet::Fleet.Sweep.Reports.readme(rule: rule, repository: .init(owner: head.owner, name: name), interface: record, checking: false),
                    in: root
                )
                if written.code == 0, !written.out.isEmpty {
                    try Fleet.Application.Compose.write(written.out, at: "\(readmes)/\(name).md")
                }
            } else if Fleet::Fleet.Sweep.Reports.renews(readme, output: checked.out), File(file).stat.isFile {
                let held = try Fleet.Application.Rename.text(at: file)
                let written = try await Self.run(
                    Fleet::Fleet.Sweep.Reports.readme(rule: rule, repository: .init(owner: head.owner, name: name), interface: record, checking: false) + ["--write"],
                    in: root
                )
                let renewed = try Fleet.Application.Rename.text(at: file)
                if renewed != held {
                    try Fleet.Application.Compose.write(renewed, at: "\(readmes)/licence/\(name).md")
                } else if written.code != 0, !written.err.contains(Fleet::Fleet.Readme.Finding.own) {
                    try Fleet.Application.Compose.write(checked.out + checked.err + written.err, at: "\(logs)/\(name).readme.txt")
                    let reason = written.err.split(separator: "\n").last.map { Swift.String($0) } ?? "`rule codes readme --write` ended with \(written.code)"
                    readme = Fleet::Fleet.Sweep.Reports.readme(readme, renewed: .refused(reason))
                }
            }
            let unmeasured = Self.notrun(
                name,
                owner: head.owner,
                sha: commit,
                detail: head.isUnreadable ? Fleet::Fleet.Sweep.Outage.beyond : "no release form",
                measuring: measuring
            )
            interface.measurement = Self.measurement(.interface, of: name, by: measuring, roots: [root], checkouts: "\(root)/.build/checkouts")
            readme.check.measurement = Self.measurement(.readme, of: name, by: measuring, roots: [root], checkouts: "\(root)/.build/checkouts")
            let (known, key) = try await Self.standard(name, owner: head.owner, sha: commit, in: root, last: last, inventory: inventory, measuring: measuring)
            if head.isUnreadable {
                return (interface, readme, unmeasured.coverage, unmeasured.laws, unmeasured.conformances, known ?? unmeasured.standard)
            }
            do throws(Fleet::Fleet.Error) {
                try Fleet.Application.Sweep.Form.apply(to: root, renames: pinned.renames)
            } catch {
                try Fleet.Application.Compose.write("\(error)\n", at: "\(logs)/\(name).fetch.txt")
                return (interface, readme, unmeasured.coverage, unmeasured.laws, unmeasured.conformances, known ?? unmeasured.standard)
            }
            let covered = try await Self.run(
                [rule, "codes", "coverage", "--json", "--build", build],
                in: root,
                timeout: Self.bounded(left: end - Swift.ContinuousClock.now)
            )
            try Fleet.Application.Compose.write(covered.out, at: "\(logs)/\(name).coverage.jsonl")
            try Fleet.Application.Compose.write(covered.err, at: "\(logs)/\(name).coverage.txt")
            if let shown = Self.shown(name, output: covered.out, error: covered.err, status: covered.code) { print(shown) }
            let judged = try await Self.run(
                [rule, "codes", "laws", "--json", "--built", "--build", build],
                in: root,
                timeout: Self.bounded(left: end - Swift.ContinuousClock.now)
            )
            try Fleet.Application.Compose.write(judged.out, at: "\(logs)/\(name).laws.jsonl")
            try Fleet.Application.Compose.write(judged.err, at: "\(logs)/\(name).laws.txt")
            let probe = "\(build)/conformances/probe"
            Fleet.Application.Sweep.remove("\(probe)/Package.resolved")
            let conformed = try await Self.run(
                [rule, "codes", "conformances", "--json", "--build", build] + Fleet.Application.Sweep.Reasons.arguments(reasons, for: name, of: head.owner),
                in: root,
                timeout: Self.bounded(left: end - Swift.ContinuousClock.now)
            )
            try Fleet.Application.Compose.write(conformed.out, at: "\(logs)/\(name).conformances.jsonl")
            try Fleet.Application.Compose.write(conformed.err, at: "\(logs)/\(name).conformances.txt")
            var coverage = Fleet::Fleet.Sweep.Reports.coverage(name: name, owner: head.owner, sha: commit, status: covered.code, output: covered.out, error: covered.err)
            var conformances = Fleet::Fleet.Sweep.Reports.conformances(name: name, owner: head.owner, sha: commit, status: conformed.code, output: conformed.out, error: conformed.err)
            coverage.measurement = Self.measurement(.coverage, of: name, by: measuring, roots: [root, "\(root)/Tests"], checkouts: "\(build)/checkouts")
            var laws = Fleet::Fleet.Sweep.Reports.laws(
                name: name,
                owner: head.owner,
                sha: commit,
                status: judged.code,
                output: judged.out,
                error: judged.err,
                passed: Fleet::Fleet.Sweep.Reports.passed(covered.out, status: covered.code)
            )
            laws.measurement = Self.measurement(.laws, of: name, by: measuring, roots: [root, "\(root)/Tests"], checkouts: "\(build)/checkouts")
            let probed = File(try Fleet.Application.Compose.path("\(probe)/Package.resolved")).stat.isFile
            conformances.measurement = Self.measurement(
                .conformances,
                of: name,
                by: measuring,
                roots: [probed ? probe : root],
                checkouts: probed ? "\(probe)/.build/checkouts" : "\(build)/checkouts"
            )
            if !census.isEmpty, !run.isEmpty {
                for (kind, line) in [("coverage", coverage), ("conformances", conformances)] where line.state != .notrun {
                    let made = try await Self.run(
                        [
                            census, "report", "--kind", kind, "--repository", repository, "--run", run, "--platform", "linux",
                            "--out", "\(records)/\(kind)/\(name).json", root, "\(logs)/\(name).\(kind).jsonl",
                        ],
                        in: root
                    )
                    if made.code != 0 { try Fleet.Application.Compose.write(made.err, at: "\(logs)/\(name).\(kind).report.txt") }
                }
            }
            var standard = known ?? unmeasured.standard
            if known == nil {
                let shown = try await Self.run(
                    [rule, "codes", "standard", "--json", "--repository", repository, "--build", build] + (inventory.isEmpty ? [] : ["--inventory", inventory]),
                    in: root
                )
                try Fleet.Application.Compose.write(shown.out, at: "\(logs)/\(name).standard.jsonl")
                try Fleet.Application.Compose.write(shown.err, at: "\(logs)/\(name).standard.txt")
                standard = Fleet::Fleet.Sweep.Reports.standard(name: name, owner: head.owner, sha: commit, status: shown.code, output: shown.out, error: shown.err)
                standard.measurement = key
            }
            if counting, coverage.state != .notrun {
                do throws(Fleet::Fleet.Error) {
                    try await count(name, repository: repository, root: root, rule: rule, census: census, logs: logs, build: build, records: records)
                } catch {
                    print("\(name): tests not counted: \(error)")
                }
            }
            return (interface, readme, coverage, laws, conformances, standard)
        }

        static func last(in work: Swift.String) throws(Fleet::Fleet.Error) -> JSON {
            let file = "\(work)/last.json"
            guard File(try Fleet.Application.Compose.path(file)).stat.isFile else { return .null }
            return try Fleet.Application.Sweep.read(file)["standard"]
        }

        static func standard(
            _ name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            in root: Swift.String,
            last: JSON,
            inventory: Swift.String,
            measuring: Fleet.Application.Sweep.Measuring
        ) async throws(Fleet::Fleet.Error) -> (known: Sweep::Sweep.Check?, key: Sweep::Sweep.Measurement) {
            let read = try await run(["git", "ls-tree", "HEAD", "--", "Package.swift", "Sources", "Tests"], in: root)
            guard read.code == 0 else { throw .repository("git cannot read the tree of \(name): \(read.err)") }
            let names = try Fleet.Application.Standard.isTagged(in: root)
            var excluded: [Fleet::Fleet.Inventory.Row.Exclusion]? = []
            if names {
                do throws(Fleet::Fleet.Error) {
                    excluded = try await Fleet.Inventory.obtain(inventory)["\(owner)/\(name)"]?.excludes
                } catch {
                    excluded = nil
                }
            }
            let key = Sweep::Sweep.Measurement(
                content: read.out + (excluded ?? []).map { "\($0.what) \($0.reason) \($0.detail)\n" }.joined(),
                beneath: [:],
                outside: [:],
                compiler: measuring.compiler,
                machine: "",
                check: Fleet.Application.Sweep.Measuring.check(.standard, [Fleet.Application.Compose.platformName])
            )
            guard names else {
                var none = Fleet::Fleet.Sweep.Reports.notrun(name: name, owner: owner, sha: sha, detail: "no test names a clause")
                none.state = .empty
                none.measurement = key
                return (none, key)
            }
            let kept: Sweep::Sweep.Check?
            do throws(JSON.Error) { kept = last.isNull ? nil : try .init(json: last) } catch { kept = nil }
            guard excluded != nil, var known = kept, known.owner == owner, known.measurement?.key == key.key else { return (nil, key) }
            known.sha = sha
            return (known, key)
        }

        typealias Lines = (
            interface: Sweep::Sweep.Check, readme: Sweep::Sweep.Readme, coverage: Sweep::Sweep.Check, laws: Sweep::Sweep.Check, conformances: Sweep::Sweep.Check,
            standard: Sweep::Sweep.Check
        )

        static let methods: [Fleet::Fleet.Sweep.Method] = [.interface, .readme, .coverage, .laws, .conformances, .standard]

        static func json(_ lines: Lines) throws(Fleet::Fleet.Error) -> [JSON] {
            [
                try lines.interface.written(), try lines.readme.written(), try lines.coverage.written(),
                try lines.laws.written(), try lines.conformances.written(), try lines.standard.written(),
            ]
        }

        static func lines(_ kept: [JSON]) throws(Fleet::Fleet.Error) -> Lines {
            var left = kept[...]
            func next() -> JSON { left.popFirst() ?? .null }
            do throws(JSON.Error) {
                return (
                    try .init(json: next()), try .init(json: next()), try .init(json: next()), try .init(json: next()), try .init(json: next()), try .init(json: next())
                )
            } catch {
                throw .configuration("a kept report cannot be read: \(error)")
            }
        }

        private static func measurement(
            _ method: Fleet::Fleet.Sweep.Method,
            of name: Swift.String,
            by measuring: Fleet.Application.Sweep.Measuring,
            roots: [Swift.String] = [],
            checkouts: Swift.String = ""
        ) -> Sweep::Sweep.Measurement? {
            let check = Fleet.Application.Sweep.Measuring.check(method, [Fleet.Application.Compose.platformName])
            return measuring.measurement(of: name, check: check, roots: roots, checkouts: checkouts)
        }

        private static func notrun(
            _ name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            detail: Swift.String,
            measuring: Fleet.Application.Sweep.Measuring
        ) -> Lines {
            func line(_ method: Fleet::Fleet.Sweep.Method) -> Sweep::Sweep.Check {
                var line = Fleet::Fleet.Sweep.Reports.notrun(name: name, owner: owner, sha: sha, detail: detail)
                line.measurement = measurement(method, of: name, by: measuring)
                return line
            }
            return (line(.interface), .init(check: line(.readme)), line(.coverage), line(.laws), line(.conformances), line(.standard))
        }

        private static func held() async -> [Swift.String: Fleet::Fleet.Sweep.Tag] {
            do throws(Fleet::Fleet.Error) {
                return Fleet::Fleet.Sweep.Tag.held(
                    in: try await Fleet::Fleet.Inventory.text("", from: Fleet.Application.Tag.Readiness.location, as: "census's readiness", option: "--census")
                )
            } catch {
                Console.Output.error("rule codes sweep reports: every version tag is read again: \(error)\n")
                return [:]
            }
        }

        private func tagged(
            _ name: Swift.String,
            owner: Swift.String,
            held: Fleet::Fleet.Sweep.Tag?,
            census: Swift.String,
            fleet: Swift.String,
            logs: Swift.String,
            records: Swift.String,
            until end: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) {
            let listed = try await Self.run(["git", "ls-remote", "--tags", "https://github.com/\(owner)/\(name)"], in: fleet)
            guard listed.code == 0 else { throw .repository("its tags could not be listed: \(listed.err)") }
            guard let tag = Fleet::Fleet.Sweep.Tag.latest(in: listed.out), tag != held else { return }
            let tags = "\(fleet)/tags"
            try await Fleet.Application.Sweep.fetch(name, at: .init(sha: tag.head.description, owner: owner), into: tags)
            let root = "\(tags)/\(name)"
            defer { Fleet.Application.Sweep.remove(root) }
            let read = try await Self.run(
                [
                    census, "interface", "--repository", "\(owner)/\(name)", "--run", run, "--platform", "linux", "--tag", tag.name,
                    "--out", "\(records)/interface/\(name).tag.json", root,
                ],
                in: root,
                timeout: Self.bounded(left: end - Swift.ContinuousClock.now)
            )
            try Fleet.Application.Compose.write(read.err, at: "\(logs)/\(name).tag.txt")
            guard read.code == 0 else { throw .process("census interface ended with \(read.code) at the tag \(tag.name)") }
            print("\(name): the interface at the tag \(tag.name) is read")
        }

        private static func counted(_ tests: Swift.String, work: Swift.String) -> Swift.Set<Swift.String> {
            let names = tests.split(separator: " ").map(Swift.String.init)
            guard !names.isEmpty else { return [] }
            do throws(Fleet::Fleet.Error) {
                return Fleet::Fleet.Sweep.Reports.tested(names, in: try Fleet.Application.Sweep.graph("\(work)/graph.json"))
            } catch {
                Console.Output.error("rule codes sweep reports: no tests are counted: \(error)\n")
                return []
            }
        }

        private func count(
            _ name: Swift.String,
            repository: Swift.String,
            root: Swift.String,
            rule: Swift.String,
            census: Swift.String,
            logs: Swift.String,
            build: Swift.String,
            records: Swift.String
        ) async throws(Fleet::Fleet.Error) {
            let started = Swift.ContinuousClock.now
            let counted = try await Self.run([rule, "codes", "test", "--required", "--json", "--built", build], in: root)
            try Fleet.Application.Compose.write(counted.out, at: "\(logs)/\(name).tests.jsonl")
            try Fleet.Application.Compose.write(counted.err, at: "\(logs)/\(name).tests.txt")
            print("\(name): tests counted in \((Swift.ContinuousClock.now - started).components.seconds) s, exit \(counted.code)")
            guard !census.isEmpty, !run.isEmpty, !counted.out.isEmpty else { return }
            let made = try await Self.run(
                [
                    census, "report", "--kind", "tests", "--repository", repository, "--run", run, "--platform", "linux",
                    "--out", "\(records)/tests/\(name).json", root, "\(logs)/\(name).tests.jsonl",
                ],
                in: root
            )
            if made.code != 0 { try Fleet.Application.Compose.write(made.err, at: "\(logs)/\(name).tests.report.txt") }
        }

        static func bounded(left: Swift.Duration) -> Swift.Duration {
            Swift.max(.seconds(1800), Swift.min(.seconds(7200), left))
        }

        static func shown(_ name: Swift.String, output: Swift.String, error: Swift.String, status: Swift.Int) -> Swift.String? {
            guard !Fleet::Fleet.Sweep.Reports.passed(output, status: status), !error.isEmpty else { return nil }
            return "::group::Coverage of \(name)\n\(error)\n::endgroup::"
        }

        static func run(
            _ program: [Swift.String],
            in directory: Swift.String,
            timeout: Swift.Duration = .seconds(1800)
        ) async throws(Fleet::Fleet.Error) -> (code: Swift.Int, out: Swift.String, err: Swift.String) {
            let ended = try await Fleet.Application.Sweep.step(program, in: directory, until: .now + timeout)
            return (ended.code, ended.out, ended.err)
        }
    }
#endif
