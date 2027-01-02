#if Command
    import NIST_FIPS_180
    package import Command
    import Console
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
    import Fleet_Counted
    import Fleet_Reason
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        // UNFROZEN: the command will gain options.
        @Memberwise
        package struct Checks: Sendable, Command::Command.`Protocol` {
            package var shard: Swift.Int = 1
            package var work: Swift.String = "work"
            package var rule: Swift.String = ""
            package var hidden: Swift.Bool = false
            package var places: Swift.Bool = false
            package var census: Swift.String = ""
            package var run: Swift.String = ""
            package var deadline: Swift.Int = 18000
            package var image: Swift.String = ""
        }
    }

    extension Fleet.Application.Sweep.Checks {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "checks",
                abstract: "Run the checks allocations and validate, and the report unused, of the repositories of one shard at the sweep's heads.",
                discussion: """
                    The work directory holds checks.json ({"shards": [[names]]}, which `rule codes sweep choose \
                    --checks` writes), or hidden.json with --hidden, heads.json and graph.json. Each repository of the shard is fetched into \
                    <work>/checkfleet. For the allocation, hop and hidden-dependency counts its dependencies are taken at their commits of \
                    heads.json, fetched into <work>/pinned and given to SwiftPM as mirrors; a count in which one resolves to \
                    another commit is notrun. These run in it: rule codes allocations --count --json, with one build directory for the \
                    whole shard at <work>/checkbuild, with the written reasons of <work>/reasons.json when the work holds it, rule codes ci -- package validate (with <work>/inventory.json when the work holds it; it runs for every repository of the shard \
                    before the first count, so the time the others take drops none of its lines), and rule codes unused --json with the repository's dependents of graph.json fetched into \
                    <work>/userfleet. It writes one line for each repository to <work>/allocations-<shard>.jsonl, \
                    <work>/validate-<shard>.jsonl, in the shape census record reads, \
                    <work>/unused-<shard>.jsonl, and each command's output to <work>/checklogs. With --census and --run, it \
                    also writes with census report what census post --kind unused sends, to <work>/reports/unused/<name>.json. With --hidden, it runs the \
                    hidden-dependency count and the hop count instead, on any platform: swift build -c release in \
                    <work>/hiddenbuild rule codes hidden --json and, on the same build, rule codes hops --json and rule codes secrets --json, which has \
                    \(secretsLimit / 60) minutes for each repository, with one line for each \
                    repository to <work>/hidden-<shard>.jsonl, to <work>/hops-<shard>.jsonl and to <work>/secrets-<shard>.jsonl, from hidden.json. With --places, it runs \
                    rule codes waivers --json and rule codes traps --json instead, with the written reasons of <work>/reasons.json and one build directory \
                    at <work>/placebuild, from places.json: a line is red while a place is left that no counting reason answers, and a \
                    command that could not measure is notrun. It writes them to <work>/waivers-<shard>.jsonl and <work>/traps-<shard>.jsonl, and with --census and --run the \
                    places of each, which census post --kind reasons sends, to <work>/reports/traps/<name>.json and \
                    <work>/reports/waivers/<name>.json; traps has \(trapsLimit / 60) minutes for each repository. Without either, each repository's allocation count and unused report may take an \
                    equal share of the time then left, among those not yet counted; one that its share stops is counted again after the others, with shares of \
                    what they left. The allocation count runs in parts of four targets (--parts), kept in <work>/parts/<name> while its \
                    count is stopped by its time, so that a later run that has that folder goes on with what is left; a count that \
                    ends removes it, so that the next count is made against the newest dependencies. <work>/parts-names-<shard>.txt \
                    names the repositories of the shard, and no other folder stays in <work>/parts. A repository it reaches after --deadline seconds from its start is \
                    not run: each of its lines is notrun. The exit status is 0 when the lines are written, 2 when the work \
                    directory could not be read.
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
                    help: .init(abstract: "The census program that writes the unused records; without it no record is written.")
                )
                Command::Command.Option(\.run, name: .long(.literal("run")), placeholder: "address", help: .init(abstract: "The address of the workflow run, for the records."))
                Command::Command.Option(\.deadline, name: .long(.literal("deadline")), placeholder: "seconds", help: .init(abstract: "The seconds the shard may take (default: 18000)."))
                Command::Command.Option(\.image, name: .long(.literal("image")), placeholder: "name", help: .init(abstract: "The image or machine the shard runs on, for the key of each line."))
                Command::Command.Flag(
                    \.hidden,
                    name: .long(.literal("hidden")),
                    help: .init(abstract: "Run the hidden-dependency count, the hop count and the secrets check of each repository instead of the two checks.")
                )
                Command::Command.Flag(
                    \.places,
                    name: .long(.literal("places")),
                    help: .init(abstract: "List the places of each repository that can crash and those that switch off the check for data races, instead of the two checks.")
                )
                Command::Command.Positional<Self, Swift.Int>(\.shard, name: "shard", placeholder: "shard", help: .init(abstract: "The shard, counted from 1."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                try await check()
            } catch {
                Console.Output.error("rule codes sweep checks: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        typealias Step = (_ program: [Swift.String], _ directory: Swift.String?, _ end: Swift.ContinuousClock.Instant) async throws(Fleet::Fleet.Error) -> (
            code: Swift.Int, out: Swift.String, err: Swift.String, late: Swift.Bool
        )

        static func stepped(
            _ program: [Swift.String],
            in directory: Swift.String?,
            until end: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) -> (code: Swift.Int, out: Swift.String, err: Swift.String, late: Swift.Bool) {
            try await Fleet.Application.Sweep.step(program, in: directory, until: end)
        }

        func check(
            by step: Step = Self.stepped,
            now: () -> Swift.ContinuousClock.Instant = { .now }
        ) async throws(Fleet::Fleet.Error) {
            let started = now()
            let end = started + .seconds(deadline)
            let work = try Fleet.Application.Sweep.Part.absolute(self.work)
            let kind = hidden ? "hidden" : places ? "places" : "checks"
            let chosen = try Fleet.Application.Sweep.read("\(work)/\(kind).json")
            let shards = chosen["shards"].array ?? []
            guard shard >= 1, let names = shards.dropFirst(shard - 1).first?.array?.map({ Swift.String($0) }) else {
                throw .configuration("\(kind).json has no shard \(shard)")
            }
            let heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
            let fleet = "\(work)/checkfleet"
            let logs = "\(work)/checklogs"
            let build = "\(work)/checkbuild"
            try Fleet.Application.Compose.make(logs)
            let rule = rule.isEmpty ? CommandLine.arguments.prefix(1).joined() : rule
            let graph = try Fleet.Application.Sweep.graph("\(work)/graph.json")
            let version = try await step(["swift", "--version"], nil, end)
            let reasons = try Fleet.Application.Sweep.Reasons(in: work)
            let measuring = Fleet.Application.Sweep.Measuring(
                graph: Self.nodes(of: graph),
                version: version.out + version.err,
                machine: image,
                reasons: Fleet.Application.Sweep.Reasons.safe(in: reasons, of: heads)
            )
            var pinned = Fleet.Application.Sweep.Pinned(heads: heads, graph: measuring.graph, directory: "\(work)/pinned")
            let listed = try Fleet.Application.Sweep.Listing.Shard(
                in: work,
                id: "\(kind)-\(shard)",
                measuring: measuring,
                kinds: hidden ? Self.counted : places ? Self.placed.map(\.rawValue) : ["allocations", "validate"]
            )
            pinned.versions = listed?.listing.list.resolved
            if hidden {
                var keys: [Swift.String: Swift.String] = [:]
                for (name, key) in chosen["keys"].object ?? [] { keys[name] = Swift.String(key) }
                try await count(
                    Self.counted,
                    names,
                    heads: heads,
                    keys: keys,
                    measuring: measuring,
                    pinned: pinned,
                    listed: listed,
                    fleet: fleet,
                    logs: logs,
                    build: "\(work)/hiddenbuild",
                    rule: rule,
                    work: work,
                    end: end,
                    by: step
                )
                return
            }
            if places {
                try await place(
                    names,
                    heads: heads,
                    measuring: measuring,
                    pinned: pinned,
                    listed: listed,
                    reasons: reasons,
                    folders: (fleet: fleet, logs: logs, build: "\(work)/placebuild", records: "\(work)/reports"),
                    rule: rule,
                    work: work,
                    end: end,
                    by: step
                )
                return
            }
            let users = "\(work)/userfleet"
            let records = "\(work)/reports/unused"
            try Fleet.Application.Compose.make(users)
            try Fleet.Application.Compose.make(records)
            let census = census.isEmpty ? "" : try Fleet.Application.Conformances.absolute(self.census)
            let unusedFile = "\(work)/unused-\(shard).jsonl"
            var unused = ""
            let allocationsFile = "\(work)/allocations-\(shard).jsonl"
            let validateFile = "\(work)/validate-\(shard).jsonl"
            var allocations = ""
            var validate = ""
            let allocationsCheck = Fleet.Application.Sweep.Measuring.check(.allocations, [Fleet.Application.Compose.platformName])
            func counting(_ name: Swift.String, _ head: Fleet.Application.Sweep.Head) -> Swift.String {
                Fleet.Application.Sweep.Reasons.check(allocationsCheck, reading: Fleet::Fleet.Reason.Claim.allocations, of: .init(owner: head.owner, name: name), in: reasons)
            }
            let inventoryFile = "\(work)/inventory.json"
            var inventory: Fleet::Fleet.Inventory?
            if File(try Fleet.Application.Compose.path(inventoryFile)).stat.isFile {
                inventory = try await Fleet::Fleet.Inventory.obtain(inventoryFile)
            }
            func validating(_ name: Swift.String, _ head: Fleet.Application.Sweep.Head) -> Swift.String {
                Fleet.Application.Sweep.Measuring.check(
                    .validate,
                    [Fleet.Application.Compose.platformName] + Fleet::Fleet.Sweep.Checks.stated(in: inventory?["\(head.owner)/\(name)"])
                )
            }
            let counts = "\(work)/parts"
            if listed == nil {
                for folder in try Fleet.Application.Allocations.folders(of: counts) where !names.contains(Fleet.Application.Allocations.basename(folder)) {
                    Fleet.Application.Sweep.remove(folder)
                }
                try Fleet.Application.Compose.write(names.map { $0 + "\n" }.joined(), at: "\(work)/parts-names-\(shard).txt")
            }
            func measured(_ name: Swift.String, _ check: Swift.String) -> Sweep::Sweep.Measurement? {
                measuring.measurement(of: name, check: check, roots: ["\(build)/allocations"], checkouts: "\(build)/allocations/.build/checkouts")
            }
            func refused(
                _ name: Swift.String,
                _ head: Fleet.Application.Sweep.Head,
                _ detail: Swift.String
            ) throws(Fleet::Fleet.Error) -> (
                allocations: Sweep::Sweep.Allocations, validate: Sweep::Sweep.Check
            ) {
                var lines = Fleet::Fleet.Sweep.Checks.notrun(name: name, owner: head.owner, sha: try head.commit(of: name), detail: detail)
                lines.allocations.measurement = measured(name, allocationsCheck)
                lines.validate.measurement = measured(name, validating(name, head))
                return (lines.allocations, lines.validate)
            }
            func uncounted(_ name: Swift.String, _ head: Fleet.Application.Sweep.Head, _ detail: Swift.String) throws(Fleet::Fleet.Error) {
                allocations += try refused(name, head, detail).allocations.written().serialize() + "\n"
                unused += Fleet::Fleet.Sweep.Unused.notrun(name: name, sha: Git.Object.ID(rawValue: head.sha), detail: detail).owned(by: head.owner).serialize() + "\n"
                try Fleet.Application.Compose.write(allocations, at: allocationsFile)
                try Fleet.Application.Compose.write(unused, at: unusedFile)
            }
            let absent = listed == nil ? [] : Fleet::Fleet.Counted.Scratch.measuring.filter { heads[$0] == nil }
            let unlisted = "the list does not hold \(absent.joined(separator: ", ")), which the count is made with"
            var due: [(name: Swift.String, validation: Swift.String)] = []
            var unfetched: Swift.Set<Swift.String> = []
            var reused: [Swift.String: [Sweep::Sweep.List.Kept.Line]] = [:]
            func validated(_ said: Sweep::Sweep.Check, of name: Swift.String) throws(Fleet::Fleet.Error) {
                due.append((name, "\(said.state)"))
                validate += try said.written().serialize() + "\n"
                try Fleet.Application.Compose.write(validate, at: validateFile)
            }
            for name in names {
                let head = heads[name] ?? .init(sha: "")
                let commit = try head.commit(of: name)
                if let lines = try listed?.lines(of: name, owner: head.owner, checks: [("allocations", counting(name, head)), ("validate", validating(name, head))]),
                    let line = lines.last
                {
                    reused[name] = lines
                    due.append((name, ""))
                    validate += line.reused(at: commit).serialize() + "\n"
                    try Fleet.Application.Compose.write(validate, at: validateFile)
                    continue
                }
                guard absent.isEmpty else {
                    try validated(try refused(name, head, unlisted).validate, of: name)
                    continue
                }
                if now() >= end {
                    try validated(try refused(name, head, Self.late).validate, of: name)
                    continue
                }
                do throws(Fleet::Fleet.Error) {
                    try await Fleet.Application.Sweep.fetch(name, at: head, into: fleet)
                } catch {
                    try Fleet.Application.Compose.write("\(error)\n", at: "\(logs)/\(name).fetch.txt")
                    unfetched.insert(name)
                    try validated(try refused(name, head, "not fetched").validate, of: name)
                    continue
                }
                let root = "\(fleet)/\(name)"
                let stated = File(try Fleet.Application.Compose.path("\(work)/inventory.json")).stat.isFile
                let package = try await step(
                    [rule, "codes", "ci", "--", "package", "validate", "--repository", "\(head.owner)/\(name)", "--root", root]
                        + (stated ? ["--inventory", "\(work)/inventory.json"] : []),
                    root,
                    end
                )
                try Fleet.Application.Compose.write(package.out + package.err, at: "\(logs)/\(name).validate.txt")
                if package.late {
                    try validated(try refused(name, head, Self.cut).validate, of: name)
                    continue
                }
                var said = Fleet::Fleet.Sweep.Checks.validate(name: name, owner: head.owner, sha: commit, status: package.code, output: package.out + package.err)
                said.measurement = measured(name, validating(name, head))
                try listed?.keep(try said.written(), as: "validate", of: name, owner: head.owner, check: validating(name, head))
                try validated(said, of: name)
            }
            var isAgain = false
            var stopped: [Swift.String: Swift.String] = [:]
            while !due.isEmpty {
                var cut: [(name: Swift.String, validation: Swift.String)] = []
                for (index, (name, validation)) in due.enumerated() {
                    let head = heads[name] ?? .init(sha: "")
                    let sha = head.sha
                    let commit = try head.commit(of: name)
                    if let counted = reused[name]?.first {
                        allocations += counted.reused(at: commit).serialize() + "\n"
                        try Fleet.Application.Compose.write(allocations, at: allocationsFile)
                        print("\(name): allocations and validate reused from \(counted.origin.run)")
                        continue
                    }
                    guard absent.isEmpty else {
                        try uncounted(name, head, unlisted)
                        continue
                    }
                    if now() >= end {
                        let detail = isAgain ? stopped[name] ?? Self.cut : Self.late
                        try uncounted(name, head, detail)
                        print("\(name): \(detail)")
                        Fleet.Application.Sweep.remove("\(fleet)/\(name)")
                        continue
                    }
                    if unfetched.contains(name) {
                        try uncounted(name, head, "not fetched")
                        continue
                    }
                    let root = "\(fleet)/\(name)"
                    let t0 = now()
                    let share = t0 + (end - t0) / Swift.max(due.count - index, 1)
                    let platforms = measuring.graph[name]?.platforms ?? []
                    let offplatform = Fleet::Fleet.Sweep.Checks.offplatform(name: name, owner: head.owner, sha: commit, platforms: platforms, os: Fleet.Application.Compose.platformName)
                    var count = (code: 0, out: "", err: "")
                    var late = false
                    var unpinned: Swift.String?
                    if offplatform == nil, !head.isUnreadable {
                        do throws(Fleet::Fleet.Error) {
                            try await pinned.pin(root, to: [name] + Fleet::Fleet.Counted.Scratch.measuring)
                            try Fleet.Application.Sweep.Form.apply(to: root, renames: pinned.renames)
                        } catch {
                            try Fleet.Application.Compose.write("\(error)\n", at: "\(logs)/\(name).fetch.txt")
                            try uncounted(name, head, "a dependency could not be fetched at the sweep's head")
                            Fleet.Application.Sweep.remove(root)
                            continue
                        }
                        let kept = try Fleet.Application.Conformances.absolute(work)
                        let inventory = File(try Fleet.Application.Compose.path("\(kept)/inventory.json")).stat.isFile
                        let ran = try await step(
                            [rule, "codes", "allocations", "--count", "--json", "--build", build, "--baselines", "\(kept)/baselines\(listed.map { "-\($0.listing.list.digest.hex)" } ?? "")"]
                                + ["--parts", "4"] + (listed == nil ? ["--keep", "\(counts)/\(name)"] : [])
                                + Fleet.Application.Sweep.Reasons.arguments(reasons, for: name, of: head.owner)
                                + (inventory ? ["--inventory", "\(kept)/inventory.json"] : []),
                            root,
                            share
                        )
                        count = (ran.code, ran.out, ran.err)
                        late = late || ran.late
                        if let counting = Fleet.Application.Allocations.counting(in: ran.err), ran.late { stopped[name] = "\(Self.cut): \(counting)" }
                        try Fleet.Application.Compose.write(count.out, at: "\(logs)/\(name).allocations.jsonl")
                        try Fleet.Application.Compose.write(count.err, at: "\(logs)/\(name).allocations.txt")
                        try pinned.unpin(root)
                        try Fleet.Application.Sweep.Form.restore(root, to: commit)
                        unpinned = try Fleet.Application.Sweep.Pinned.mismatch(
                            in: "\(build)/allocations/.build/checkouts",
                            at: heads,
                            mirrors: pinned.directory
                        )
                    }
                    let named =
                        late
                        ? (line: JSON.null, late: true)
                        : listed != nil || head.isUnreadable
                            ? (
                                line: Fleet::Fleet.Sweep.Unused.notrun(
                                    name: name,
                                    sha: commit,
                                    detail: head.isUnreadable ? Fleet::Fleet.Sweep.Outage.beyond : "a sweep of a list reads no unused name"
                                ),
                                late: false
                            )
                            : try await self.unused(
                                name,
                                owner: head.owner,
                                sha: sha,
                                root: root,
                                users: Fleet::Fleet.Sweep.Unused.dependents(of: name, in: graph),
                                heads: heads,
                                places: (fleet: users, logs: logs, build: build, records: records),
                                rule: rule,
                                census: census,
                                end: share,
                                by: step
                            )
                    if late || named.late {
                        guard isAgain else {
                            cut.append((name, validation))
                            continue
                        }
                    }
                    if late {
                        try uncounted(name, head, stopped[name] ?? Self.cut)
                        print("\(name): \(stopped[name] ?? Self.cut)")
                        Fleet.Application.Sweep.remove(root)
                        continue
                    }
                    let kept =
                        named.late
                        ? Fleet::Fleet.Sweep.Unused.notrun(name: name, sha: commit, detail: Self.cut)
                        : named.line
                    var counted =
                        offplatform ?? Fleet::Fleet.Sweep.Checks.allocations(name: name, owner: head.owner, sha: commit, status: count.code, output: count.out, error: count.err)
                    if offplatform == nil, head.isUnreadable {
                        counted = Fleet::Fleet.Sweep.Checks.notrun(name: name, owner: head.owner, sha: commit, detail: Fleet::Fleet.Sweep.Outage.beyond).allocations
                    } else if let unpinned {
                        counted = Fleet::Fleet.Sweep.Checks.notrun(name: name, owner: head.owner, sha: commit, detail: Self.unpinned + unpinned).allocations
                    }
                    counted.measurement = measured(name, allocationsCheck)
                    try listed?.keep(try counted.written(), as: "allocations", of: name, owner: head.owner, check: counting(name, head))
                    allocations += try counted.written().serialize() + "\n"
                    unused += kept.owned(by: head.owner).serialize() + "\n"
                    try Fleet.Application.Compose.write(allocations, at: allocationsFile)
                    try Fleet.Application.Compose.write(unused, at: unusedFile)
                    let seconds = (now() - t0).attoseconds / 1_000_000_000_000_000_000
                    print(
                        "\(name): allocations \(counted.check.state) (\(counted.check.detail)), validate \(validation), unused \(Swift.String(kept["state"])) (\(Swift.String(kept["detail"]))), \(seconds) s"
                    )
                    if listed == nil { Fleet.Application.Sweep.remove("\(counts)/\(name)") }
                    Fleet.Application.Sweep.remove(root)
                }
                due = cut
                isAgain = true
            }
            print("shard \(shard): \(names.count) repositories in \((Swift.ContinuousClock.now - started).attoseconds / 1_000_000_000_000_000_000) s")
        }

        private func unused(
            _ name: Swift.String,
            owner: Swift.String,
            sha: Swift.String,
            root: Swift.String,
            users: [Swift.String],
            heads: [Swift.String: Fleet.Application.Sweep.Head],
            places: (fleet: Swift.String, logs: Swift.String, build: Swift.String, records: Swift.String),
            rule: Swift.String,
            census: Swift.String,
            end: Swift.ContinuousClock.Instant,
            by step: Step
        ) async throws(Fleet::Fleet.Error) -> (line: JSON, late: Swift.Bool) {
            let missing = await Fleet.Application.Sweep.fetch(users, heads: heads, into: places.fleet)
            let found = try await step(
                [rule, "codes", "unused", "--json", "--fleet", places.fleet, "--build", places.build],
                root,
                end
            )
            if found.late { return (.null, true) }
            try Fleet.Application.Compose.write(found.out, at: "\(places.logs)/\(name).unused.jsonl")
            try Fleet.Application.Compose.write(
                found.err + missing.map { "not fetched: \($0.name): \($0.error)\n" }.joined(),
                at: "\(places.logs)/\(name).unused.txt"
            )
            let line = Fleet::Fleet.Sweep.Unused.line(name: name, sha: Git.Object.ID(rawValue: sha), status: found.code, output: found.out, error: found.err, missing: missing.count)
            if !census.isEmpty, !run.isEmpty, Swift.String(line["state"]) != "notrun" {
                let made = try await step(
                    [
                        census, "report", "--kind", "unused", "--repository", "\(owner)/\(name)", "--run", run, "--platform", "linux",
                        "--out", "\(places.records)/\(name).json", root, "\(places.logs)/\(name).unused.jsonl",
                    ],
                    root,
                    end
                )
                if made.late { return (line, true) }
                if made.code != 0 { try Fleet.Application.Compose.write(made.err, at: "\(places.logs)/\(name).unused.report.txt") }
            }
            return (line, false)
        }

        private func count(
            _ kinds: [Swift.String],
            _ names: [Swift.String],
            heads: [Swift.String: Fleet.Application.Sweep.Head],
            keys: [Swift.String: Swift.String],
            measuring: Fleet.Application.Sweep.Measuring,
            pinned: Fleet.Application.Sweep.Pinned,
            listed: Fleet.Application.Sweep.Listing.Shard?,
            fleet: Swift.String,
            logs: Swift.String,
            build: Swift.String,
            rule: Swift.String,
            work: Swift.String,
            end: Swift.ContinuousClock.Instant,
            by step: Step
        ) async throws(Fleet::Fleet.Error) {
            var lines: [Swift.String: Swift.String] = [:]
            func write(_ said: JSON, _ kind: Swift.String, of name: Swift.String) throws(Fleet::Fleet.Error) {
                let text = lines[kind, default: ""] + said.serialize() + "\n"
                lines[kind] = text
                try Fleet.Application.Compose.write(text, at: "\(work)/\(kind)-\(shard).jsonl")
                print("\(name): \(kind) \(Swift.String(said["state"])) (\(Swift.String(said["detail"])))")
            }
            func check(_ kind: Swift.String) -> Swift.String {
                let method: Fleet::Fleet.Sweep.Method =
                    switch kind {
                    case "hidden": .hidden
                    case "secrets": .secrets
                    default: .hops
                    }
                return Fleet.Application.Sweep.Measuring.check(method, [Fleet.Application.Compose.platformName])
            }
            for kind in kinds { try Fleet.Application.Compose.write("", at: "\(work)/\(kind)-\(shard).jsonl") }
            for name in names {
                let head = heads[name] ?? .init(sha: "")
                let commit = try head.commit(of: name)
                let root = "\(fleet)/\(name)"
                if let kept = try listed?.lines(of: name, owner: head.owner, checks: kinds.map { ($0, check($0)) }) {
                    for (kind, line) in zip(kinds, kept) { try write(line.reused(at: commit, count: keys[name]), kind, of: name) }
                    continue
                }
                func keep(_ said: JSON, _ kind: Swift.String, of name: Swift.String) throws(Fleet::Fleet.Error) {
                    try listed?.keep(said, as: kind, of: name, owner: head.owner, check: check(kind))
                    try write(said, kind, of: name)
                }
                var partial: Swift.String?
                func line(
                    _ kind: Swift.String,
                    status: Swift.Int,
                    output: Swift.String = "",
                    error: Swift.String
                ) throws(Fleet::Fleet.Error) -> JSON {
                    try Self.line(
                        kind,
                        name: name,
                        owner: head.owner,
                        sha: commit,
                        key: keys[name] ?? "",
                        measurement: measuring.measurement(of: name, check: check(kind), roots: [root], checkouts: "\(build)/checkouts"),
                        status: status,
                        output: output,
                        error: error,
                        partial: partial
                    )
                }
                if Swift.ContinuousClock.now >= end {
                    for kind in kinds { try keep(try line(kind, status: 2, error: Self.late), kind, of: name) }
                    continue
                }
                if head.isUnreadable {
                    for kind in kinds { try keep(try line(kind, status: 2, error: Fleet::Fleet.Sweep.Outage.beyond), kind, of: name) }
                    continue
                }
                var unbuilt: Swift.String?
                do throws(Fleet::Fleet.Error) {
                    try await Fleet.Application.Sweep.fetch(name, at: head, into: fleet)
                    try await pinned.pin(root, to: [name])
                    try Fleet.Application.Sweep.Form.apply(to: root, renames: pinned.renames)
                    let built = try await release(of: root, into: build, log: "\(logs)/\(name).build.txt", until: end, by: step)
                    partial = built.partial
                    if let failure = built.failure {
                        unbuilt = failure
                    } else if let moved = try Fleet.Application.Sweep.Pinned.mismatch(in: "\(build)/checkouts", at: heads, mirrors: pinned.directory) {
                        unbuilt = Self.unpinned + moved
                    }
                } catch {
                    try Fleet.Application.Compose.write("\(error)\n", at: "\(logs)/\(name).fetch.txt")
                    unbuilt = "not fetched"
                }
                for kind in kinds {
                    if let unbuilt {
                        try keep(try line(kind, status: 2, error: unbuilt), kind, of: name)
                        continue
                    }
                    let limit = kind == "secrets" ? Swift.min(end, .now + .seconds(Self.secretsLimit)) : end
                    let counted = try await step([rule, "codes", kind, "--json", "--build", build], root, limit)
                    try Fleet.Application.Compose.write(counted.out + counted.err, at: "\(logs)/\(name).\(kind).txt")
                    guard !counted.late else {
                        try keep(try line(kind, status: 2, error: limit < end && Swift.ContinuousClock.now >= limit ? Self.overran : Self.cut), kind, of: name)
                        continue
                    }
                    try keep(try line(kind, status: counted.code, output: counted.out, error: counted.err), kind, of: name)
                }
                Fleet.Application.Sweep.remove(root)
            }
        }

        static func nodes(of graph: [Fleet::Fleet.Composition.Plan.Node]) -> [Swift.String: Fleet::Fleet.Composition.Plan.Node] {
            graph.reversed().reduce(into: [:]) { nodes, node in nodes[node.name] = node }
        }

        static let counted = ["hidden", "hops", "secrets"]
        static let secretsLimit = 1800
        static let overran = "rule codes secrets took longer than \(secretsLimit / 60) minutes"
        static let unpinned = "a dependency did not resolve at the sweep's head: "
        static let late = "the shard's time ran out before this repository"
        static let unbuilt = "not built in release"
        static let cut = "the shard's time ran out while this repository was checked"

        private static func line(
            _ kind: Swift.String,
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            key: Swift.String,
            measurement: Sweep::Sweep.Measurement?,
            status: Swift.Int,
            output: Swift.String,
            error: Swift.String,
            partial: Swift.String?
        ) throws(Fleet::Fleet.Error) -> JSON {
            let note = partial.map { "; \($0)" } ?? ""
            if kind == "hidden" {
                var counted = Fleet::Fleet.Sweep.Checks.hidden(name: name, owner: owner, sha: sha, key: key, status: status, output: output, error: error)
                counted.check.measurement = measurement
                counted.check.detail += note
                return try counted.written()
            }
            if kind == "secrets" {
                var checked = Fleet::Fleet.Sweep.Checks.secrets(name: name, owner: owner, sha: sha, status: status, output: output, error: error)
                checked.measurement = measurement
                checked.detail += note
                return try checked.written()
            }
            var counted = Fleet::Fleet.Sweep.Checks.hops(name: name, owner: owner, sha: sha, key: key, status: status, output: output, error: error)
            counted.check.measurement = measurement
            counted.check.detail += note
            return try counted.written()
        }

        private func release(
            of root: Swift.String,
            into build: Swift.String,
            log: Swift.String,
            until end: Swift.ContinuousClock.Instant,
            by step: Step
        ) async throws(Fleet::Fleet.Error) -> (failure: Swift.String?, partial: Swift.String?) {
            let command = ["swift", "build", "-c", "release", "--build-path", build]
            let state = "\(build)/workspace-state.json"
            let follows = File.System.Stat.exists(at: try Fleet.Application.Compose.path(state))
            var whole = try await step(command, root, end)
            if follows, !whole.late, whole.code != 0 {
                for left in [state, "\(build)/checkouts"] { Fleet.Application.Sweep.remove(left) }
                whole = try await step(command, root, end)
            }
            var text = whole.out + whole.err
            try Fleet.Application.Compose.write(text, at: log)
            guard !whole.late else { return (Self.cut, nil) }
            guard whole.code != 0 else { return (nil, nil) }
            let error = Fleet.Application.Sweep.Package.Run.firstError(in: text).map { ": \($0)" } ?? ""
            let failure = "\(Self.unbuilt)\(error)"
            let member: Fleet::Fleet.Composition.Member
            do throws(Fleet::Fleet.Error) {
                member = try .init(checkout: File.Directory(try Fleet.Application.Compose.path(root)))
            } catch {
                return (failure, nil)
            }
            let libraries = member.manifest.products.filter { product in
                if case .library = product.kind { return true }
                return false
            }
            guard !libraries.isEmpty else { return (failure, nil) }
            for library in libraries {
                let built = try await step(command + ["--product", "\(library.name)"], root, end)
                text += built.out + built.err
                try Fleet.Application.Compose.write(text, at: log)
                guard !built.late else { return (Self.cut, nil) }
                guard built.code == 0 else { return (failure, nil) }
            }
            return (nil, "of its library products alone, as the whole package is \(failure)")
        }
    }
#endif
