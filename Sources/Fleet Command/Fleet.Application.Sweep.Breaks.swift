#if Command
    package import Command
    import Console
    import File_System
    import Git
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Time

    extension Fleet.Application.Sweep {
        // UNFROZEN: the command will gain options.
        @Memberwise
        package struct Breaks: Sendable, Command::Command.`Protocol` {
            package var shard: Swift.Int = 0
            package var work: Swift.String = "work"
            package var kept: Swift.String = ""
            package var fleet: Swift.String = "fleet"
            package var only: [Swift.String] = []
            package var machines: Swift.Int = 4
            package var full: Swift.Bool = false
            package var output: Swift.Bool = false
            package var rule: Swift.String = ""
            package var census: Swift.String = ""
            package var run: Swift.String = ""
            package var deadline: Swift.Int = 18_000
        }
    }

    extension Fleet.Application.Sweep.Breaks {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "breaks",
                abstract: "Break the code of the packages that changed, and say which changes no test notices.",
                discussion: """
                    Two steps. Without --shard it plans: it reads heads.json and graph.json in the work directory, each \
                    repository's checkout in --fleet, and --kept, the folder break/ of the branch sweeps, which holds one \
                    file for each package measured before. A package is owed when its own code or tests (Package.swift, \
                    Sources and Tests) differ from what was measured, or the check itself changed; its dependencies and \
                    the compiler do not count. A package whose other files changed keeps its result, written again at its \
                    new head, and one that could not be measured is tried again after \(Fleet::Fleet.Sweep.Broken.again / 86_400) days. The plan is written \
                    to <work>/break.json, lowest package first, one shard for each of --machines. Only packages of \
                    \(Fleet.organization) are broken; for another the check is empty.

                    With --shard it measures that shard's packages one after another until --deadline: rule codes break \
                    --json in a checkout at the sweep's head, with its dependencies at their heads, \(Self.most) changes at a \
                    time. A package the time cuts keeps its verdicts, and a later run goes on from there: the plan puts \
                    them in <work>/break. What is not \
                    reached stays owed.

                    Both write <work>/break-<shard>.jsonl, which census record reads, each package's result to \
                    <work>/\(Self.measured)/<owner>/<name>.json, which the branch keeps in break/, and, with --census and --run, the places \
                    that census report makes of it to <work>/reports/break/<name>.json, for census post --kind reasons. A \
                    result is red when a change is noticed by no test or code is run by none, with or without a written \
                    reason; census joins the places with the reasons stated, so that one stated or withdrawn later counts \
                    without another run.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.shard,
                    name: .long(.literal("shard")),
                    placeholder: "number",
                    help: .init(abstract: "Measure this shard of the plan, counted from 1; without it the plan is made.")
                )
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The sweep's work directory (default: work)."))
                Command::Command.Option(\.kept, name: .long(.literal("kept")), placeholder: "directory", help: .init(abstract: "The results kept from earlier runs; none when not given."))
                Command::Command.Option(\.fleet, name: .long(.literal("fleet")), placeholder: "directory", help: .init(abstract: "The checkouts the plan reads (default: fleet)."))
                Command::Command.Option<Self, Swift.String>.Many(
                    \.only,
                    name: .long(.literal("only")),
                    placeholder: "repository",
                    help: .init(abstract: "Plan these repositories only, also names separated by spaces. Repeat it.")
                )
                Command::Command.Option(\.machines, name: .long(.literal("machines")), placeholder: "number", help: .init(abstract: "The shards the plan makes at most (default: 4)."))
                Command::Command.Flag(\.full, name: .long(.literal("full")), help: .init(abstract: "Measure each package the plan names again, whatever was kept."))
                Command::Command.Flag(\.output, name: .long(.literal("output")), help: .init(abstract: "Write the plan's shards, as [1,…], to GITHUB_OUTPUT."))
                Command::Command.Option(\.rule, name: .long(.literal("rule")), placeholder: "file", help: .init(abstract: "The rule program the check runs as (default: this program)."))
                Command::Command.Option(
                    \.census,
                    name: .long(.literal("census")),
                    placeholder: "file",
                    help: .init(abstract: "The census program that writes the places; without it none are written.")
                )
                Command::Command.Option(\.run, name: .long(.literal("run")), placeholder: "address", help: .init(abstract: "The address of the workflow run, for the places."))
                Command::Command.Option(\.deadline, name: .long(.literal("deadline")), placeholder: "seconds", help: .init(abstract: "The seconds the shard may take (default: 18000)."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                if shard > 0 { try await measure() } else { try await plan() }
            } catch {
                Console.Output.error("rule codes sweep breaks: \(error)\n")
                Process.Exit.normal(2)
            }
        }
    }

    extension Fleet.Application.Sweep.Breaks {
        typealias Broken = Fleet::Fleet.Sweep.Broken

        static let most = 200

        static let measured = "measured"

        static let any = "any"

        static var judge: Swift.String { Fleet.Application.Sweep.Measuring.check(.break, [Fleet.Application.Compose.platformName]) }

        static var elsewhere: Swift.String { "only the code of \(Fleet.organization) is broken on purpose" }

        static var now: Swift.Int { Swift.Int(Time.Instant.realtime().seconds) }

        static func file(of name: Swift.String, _ owner: Swift.String, in directory: Swift.String) -> Swift.String { "\(directory)/\(owner)/\(name).json" }

        static func held(_ name: Swift.String, _ owner: Swift.String, in directory: Swift.String) throws(Fleet::Fleet.Error) -> Broken? {
            let file = file(of: name, owner, in: directory)
            guard !directory.isEmpty, File(try Fleet.Application.Compose.path(file)).stat.isFile else { return nil }
            let json = try Fleet.Application.Sweep.read(file)
            do throws(JSON.Error) { return try .init(json: json) } catch { return nil }
        }

        static func nodes(in work: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String: Fleet::Fleet.Composition.Plan.Node] {
            Fleet.Application.Sweep.Checks.nodes(of: try Fleet.Application.Sweep.graph("\(work)/graph.json"))
        }

        static func measurement(of node: Fleet::Fleet.Composition.Plan.Node?) -> Sweep::Sweep.Measurement? {
            node.map { .init(content: $0.content, beneath: [:], outside: [:], compiler: any, machine: any, check: judge) }
        }

        func plan(now: Swift.Int = Self.now) async throws(Fleet::Fleet.Error) {
            let work = try Fleet.Application.Sweep.Part.absolute(self.work)
            let heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
            let graph = try Fleet.Application.Sweep.graph("\(work)/graph.json")
            let nodes = Fleet.Application.Sweep.Checks.nodes(of: graph)
            let only = Swift.Set(only.flatMap { $0.split(separator: " ").map(Swift.String.init) })
            var (owed, retried): ([Swift.String], [Swift.String]) = ([], [])
            var written = Written(work: work, shard: 0)
            for name in graph.map(\.name) where only.isEmpty || only.contains(name) {
                guard let head = heads[name], !head.isUnreadable else { continue }
                let commit = try head.commit(of: name)
                let held = try Self.held(name, head.owner, in: kept)
                let root = "\(fleet)/\(name)"
                let code = head.owner == Fleet.organization ? try await Fleet.Application.Sweep.code(of: name, in: root) : ""
                let measurement = Self.measurement(of: nodes[name])
                let standing = held?.standing(code: code, judge: Self.judge, sha: commit, measurement: measurement, now: now) ?? .owed
                switch full ? .owed : standing {
                case .held: continue
                case .retried: retried.append(name)

                case .moved:
                    guard let held else { continue }
                    let moved = held.moved(to: commit, measurement: measurement)
                    try await write(moved, of: name, head, in: root, to: &written)

                case .owed:
                    guard head.owner == Fleet.organization else {
                        var check = Sweep::Sweep.Check(name: name, owner: head.owner, sha: commit, state: .empty, detail: Self.elsewhere)
                        check.measurement = measurement
                        try await write(.init(code: code, judge: Self.judge, at: now, check: check), of: name, head, in: root, to: &written)
                        continue
                    }
                    if let held, held.check == nil, held.code == code, held.judge == Self.judge { try written.keep(held, of: name, head.owner, in: "break") }
                    owed.append(name)
                }
            }
            let due = owed + retried
            let count = Swift.min(Swift.max(machines, 1), due.count)
            let shards = (0..<count).map { shard in stride(from: shard, to: due.count, by: count).map { due[$0] } }
            try Fleet.Application.Compose.write(
                JSON.object([("shards", .array(shards.map { .array($0.map(JSON.string)) }))]).serialize() + "\n",
                at: "\(work)/break.json"
            )
            print("\(owed.count) packages to measure, \(retried.count) to try again, \(written.count) results written again at their heads")
            if output { try Fleet.Application.Sweep.output(["shards=\(Fleet.Application.Sweep.Choose.numbers(count))"]) }
        }

        func measure(by step: Fleet.Application.Sweep.Checks.Step = Fleet.Application.Sweep.Checks.stepped) async throws(Fleet::Fleet.Error) {
            let end = Swift.ContinuousClock.now + .seconds(deadline)
            let work = try Fleet.Application.Sweep.Part.absolute(self.work)
            let shards = try Fleet.Application.Sweep.read("\(work)/break.json")["shards"].array ?? []
            guard let names = shards.dropFirst(shard - 1).first?.array?.map({ Swift.String($0) }) else { throw .configuration("break.json has no shard \(shard)") }
            let heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
            let nodes = try Self.nodes(in: work)
            let pinned = Fleet.Application.Sweep.Pinned(heads: heads, graph: nodes, directory: "\(work)/pinned")
            let reasons = try Fleet.Application.Sweep.Reasons(in: work)
            let (fleet, logs) = ("\(work)/checkfleet", "\(work)/checklogs")
            try Fleet.Application.Compose.make(logs)
            var written = Written(work: work, shard: shard)
            for name in names {
                guard Swift.ContinuousClock.now < end else {
                    print("\(name): not reached")
                    continue
                }
                let head = heads[name] ?? .init(sha: "")
                let commit = try head.commit(of: name)
                let root = "\(fleet)/\(name)"
                let began = Swift.ContinuousClock.now
                func said(_ status: Swift.Int, _ output: Swift.String, _ error: Swift.String) -> Sweep::Sweep.Check {
                    var check = Fleet::Fleet.Sweep.Checks.breaks(name: name, owner: head.owner, sha: commit, status: status, output: output, error: error)
                    check.measurement = Self.measurement(of: nodes[name])
                    return check
                }
                let result: Broken
                do throws(Fleet::Fleet.Error) {
                    try await Fleet.Application.Sweep.fetch(name, at: head, into: fleet)
                    let code = try await Fleet.Application.Sweep.code(of: name, in: root)
                    try await pinned.pin(root, to: [name])
                    try Fleet.Application.Sweep.Form.apply(to: root, renames: pinned.renames)
                    let record = "\(logs)/\(name).verdicts.jsonl"
                    Fleet.Application.Sweep.remove(record)
                    let earlier = try Self.held(name, head.owner, in: "\(work)/break")
                    if let earlier, earlier.check == nil { try Fleet.Application.Compose.write(Self.lines(earlier.verdicts), at: record) }
                    let ran = try await broken(name, head, in: root, record: record, logs: logs, rule: rule, reasons: reasons, until: end, by: step)
                    let verdicts = try Fleet.Application.Sweep.lines(record)
                    if ran.late, verdicts.count > earlier?.verdicts.count ?? 0 {
                        result = .init(code: code, judge: Self.judge, at: Self.now, verdicts: verdicts)
                    } else if ran.late {
                        guard name == names.first else {
                            print("\(name): the time ran out before a change was judged")
                            Fleet.Application.Sweep.remove(root)
                            continue
                        }
                        result = .init(code: code, judge: Self.judge, at: Self.now, check: said(2, "", "none of its changes was judged within \(deadline / 3600) hours"))
                    } else {
                        let lines = ran.code == 0 ? Fleet::Fleet.Sweep.Checks.places(in: ran.out) : []
                        result = .init(code: code, judge: Self.judge, at: Self.now, check: said(ran.code, ran.out, ran.err), lines: lines)
                    }
                    try pinned.unpin(root)
                    try Fleet.Application.Sweep.Form.restore(root, to: commit)
                } catch {
                    try Fleet.Application.Compose.write("\(error)\n", at: "\(logs)/\(name).fetch.txt")
                    print("\(name): \(error)")
                    Fleet.Application.Sweep.remove(root)
                    continue
                }
                try await write(result, of: name, head, in: root, to: &written)
                let seconds = (Swift.ContinuousClock.now - began).whole
                print("\(name): \(result.check.map { "\($0.state) (\($0.detail))" } ?? "\(result.verdicts.count) changes judged so far"), \(seconds) s")
                Fleet.Application.Sweep.remove(root)
            }
        }

        private func broken(
            _ name: Swift.String,
            _ head: Fleet.Application.Sweep.Head,
            in root: Swift.String,
            record: Swift.String,
            logs: Swift.String,
            rule: Swift.String,
            reasons: Fleet.Application.Sweep.Reasons?,
            until end: Swift.ContinuousClock.Instant,
            by step: Fleet.Application.Sweep.Checks.Step
        ) async throws(Fleet::Fleet.Error) -> (code: Swift.Int, out: Swift.String, err: Swift.String, late: Swift.Bool) {
            let program = rule.isEmpty ? CommandLine.arguments.prefix(1).joined() : rule
            while true {
                let ran = try await step(
                    [program, "codes", "break", "--json", "--record", record, "--most", "\(Self.most)"] + Fleet.Application.Sweep.Reasons.arguments(reasons, for: name, of: head.owner),
                    root,
                    end
                )
                try Fleet.Application.Compose.write(ran.out, at: "\(logs)/\(name).break.jsonl")
                try Fleet.Application.Compose.write(ran.err, at: "\(logs)/\(name).break.txt")
                guard !ran.late, ran.code == 0, Fleet::Fleet.Sweep.Checks.waiting(in: ran.out) > 0 else { return ran }
            }
        }

        private func write(
            _ result: Broken,
            of name: Swift.String,
            _ head: Fleet.Application.Sweep.Head,
            in root: Swift.String,
            to written: inout Written
        ) async throws(Fleet::Fleet.Error) {
            try written.keep(result, of: name, head.owner, in: Self.measured)
            guard let check = result.check else { return }
            try written.add(check)
            guard !census.isEmpty, !run.isEmpty, !result.lines.isEmpty else { return }
            let lines = "\(written.work)/reports/lines/\(name).jsonl"
            try Fleet.Application.Compose.make("\(written.work)/reports/lines")
            try Fleet.Application.Compose.make("\(written.work)/reports/break")
            try Fleet.Application.Compose.write(Self.lines(result.lines), at: lines)
            let made = try await Fleet.Application.Sweep.step(
                [
                    census, "report", "--kind", "break", "--repository", "\(head.owner)/\(name)", "--run", run, "--platform", "linux",
                    "--out", "\(written.work)/reports/break/\(name).json", root, lines,
                ],
                until: .now + .seconds(300)
            )
            guard made.code == 0 else { throw .process("census report did not write the places of \(name): \(made.err)") }
        }

        static func lines(_ lines: [JSON]) -> Swift.String { lines.map { $0.serialize() + "\n" }.joined() }
    }
#endif
