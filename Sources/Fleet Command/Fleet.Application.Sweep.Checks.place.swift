#if Command
    import JSON
    import Fleet
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep.Checks {
        static let placed: [Fleet::Fleet.Sweep.Method] = [.waivers, .traps]
        static let trapsLimit = 3600
        static let outlasted = "rule codes traps took longer than \(trapsLimit / 60) minutes"

        func place(
            _ names: [Swift.String],
            heads: [Swift.String: Fleet.Application.Sweep.Head],
            measuring: Fleet.Application.Sweep.Measuring,
            pinned: Fleet.Application.Sweep.Pinned,
            listed: Fleet.Application.Sweep.Listing.Shard?,
            reasons: Fleet.Application.Sweep.Reasons?,
            folders: (fleet: Swift.String, logs: Swift.String, build: Swift.String, records: Swift.String),
            rule: Swift.String,
            work: Swift.String,
            end: Swift.ContinuousClock.Instant,
            by step: Step
        ) async throws(Fleet::Fleet.Error) {
            let census = census.isEmpty ? "" : try Fleet.Application.Conformances.absolute(self.census)
            var lines: [Fleet::Fleet.Sweep.Method: Swift.String] = [:]
            func write(_ said: JSON, _ method: Fleet::Fleet.Sweep.Method, of name: Swift.String) throws(Fleet::Fleet.Error) {
                let text = lines[method, default: ""] + said.serialize() + "\n"
                lines[method] = text
                try Fleet.Application.Compose.write(text, at: "\(work)/\(method.rawValue)-\(shard).jsonl")
                print("\(name): \(method.rawValue) \(Swift.String(said["state"])) (\(Swift.String(said["detail"])))")
            }
            func check(_ method: Fleet::Fleet.Sweep.Method) -> Swift.String {
                Fleet.Application.Sweep.Measuring.check(method, [Fleet.Application.Compose.platformName])
            }
            for method in Self.placed {
                try Fleet.Application.Compose.write("", at: "\(work)/\(method.rawValue)-\(shard).jsonl")
                try Fleet.Application.Compose.make("\(folders.records)/\(method.rawValue)")
            }
            for name in names {
                let head = heads[name] ?? .init(sha: "")
                let commit = try head.commit(of: name)
                let root = "\(folders.fleet)/\(name)"
                if let kept = try listed?.lines(of: name, owner: head.owner, checks: Self.placed.map { ($0.rawValue, check($0)) }) {
                    for (method, line) in zip(Self.placed, kept) { try write(line.reused(at: commit), method, of: name) }
                    continue
                }
                func say(_ said: Sweep::Sweep.Check, _ method: Fleet::Fleet.Sweep.Method) throws(Fleet::Fleet.Error) {
                    var said = said
                    said.measurement = measuring.measurement(
                        of: name,
                        for: method,
                        check: check(method),
                        roots: [root],
                        checkouts: "\(folders.build)/traps/checkouts"
                    )
                    let line = try said.written()
                    try listed?.keep(line, as: method.rawValue, of: name, owner: head.owner, check: check(method))
                    try write(line, method, of: name)
                }
                func unmeasured(_ detail: Swift.String, _ methods: [Fleet::Fleet.Sweep.Method] = Self.placed) throws(Fleet::Fleet.Error) {
                    for method in methods { try say(.init(name: name, owner: head.owner, sha: commit, state: .notrun, detail: detail), method) }
                }
                func measure(_ method: Fleet::Fleet.Sweep.Method, by options: [Swift.String], until limit: Swift.ContinuousClock.Instant) async throws(Fleet::Fleet.Error) {
                    let ran = try await step(
                        [rule, "codes", method.rawValue, "--json"] + options + Fleet.Application.Sweep.Reasons.arguments(reasons, for: name, of: head.owner),
                        root,
                        limit
                    )
                    let log = "\(folders.logs)/\(name).\(method.rawValue)"
                    try Fleet.Application.Compose.write(ran.out, at: "\(log).jsonl")
                    try Fleet.Application.Compose.write(ran.err, at: "\(log).txt")
                    guard !ran.late else {
                        try unmeasured(limit < end ? Self.outlasted : Self.cut, [method])
                        return
                    }
                    if method == .traps, let moved = try Fleet.Application.Sweep.Pinned.mismatch(in: "\(folders.build)/traps/checkouts", at: heads, mirrors: pinned.directory) {
                        try unmeasured(Self.unpinned + moved, [method])
                        return
                    }
                    let said = Fleet::Fleet.Sweep.Checks.places(of: method, name: name, owner: head.owner, sha: commit, status: ran.code, output: ran.out, error: ran.err)
                    try say(said, method)
                    guard !census.isEmpty, !run.isEmpty, listed == nil, said.state != .notrun else { return }
                    let made = try await step(
                        [
                            census, "report", "--kind", method.rawValue, "--repository", "\(head.owner)/\(name)", "--run", run, "--platform", "linux",
                            "--out", "\(folders.records)/\(method.rawValue)/\(name).json", root, "\(log).jsonl",
                        ],
                        root,
                        end
                    )
                    if made.code != 0 { try Fleet.Application.Compose.write(made.err, at: "\(log).report.txt") }
                }
                guard Swift.ContinuousClock.now < end else {
                    try unmeasured(Self.late)
                    continue
                }
                guard !head.isUnreadable else {
                    try unmeasured(Fleet::Fleet.Sweep.Outage.beyond)
                    continue
                }
                do throws(Fleet::Fleet.Error) {
                    try await Fleet.Application.Sweep.fetch(name, at: head, into: folders.fleet)
                } catch {
                    try Fleet.Application.Compose.write("\(error)\n", at: "\(folders.logs)/\(name).fetch.txt")
                    try unmeasured("not fetched")
                    continue
                }
                try await measure(.waivers, by: [], until: end)
                do throws(Fleet::Fleet.Error) {
                    try await pinned.pin(root, to: [name])
                    try Fleet.Application.Sweep.Form.apply(to: root, renames: pinned.renames)
                } catch {
                    try Fleet.Application.Compose.write("\(error)\n", at: "\(folders.logs)/\(name).fetch.txt")
                    try unmeasured("a dependency could not be fetched at the sweep's head", [.traps])
                    Fleet.Application.Sweep.remove(root)
                    continue
                }
                try await measure(.traps, by: ["--build", folders.build], until: Swift.min(end, .now + .seconds(Self.trapsLimit)))
                Fleet.Application.Sweep.remove(root)
            }
        }
    }
#endif
