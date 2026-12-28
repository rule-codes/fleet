#if Command
    import Cardinal
    import File_System
    import JSON
    import Process
    import Rule
    import Rule_Composition
    import Rule_Sweep
    import Sweep

    extension Rule.Application.Sweep.Part.Run {
        struct Built {
            var seconds: Swift.Int
            var rounds: Swift.Int
            var lost: Swift.String?
            var apart: [Swift.String] = []
        }

        mutating func build(fleet: Swift.String, logs: Swift.String) async throws(Rule::Rule.Error) -> Built {
            let started = Swift.ContinuousClock.now
            var arguments: [Swift.String] = []
            let members = Swift.Set(plan.members)
            for name in plan.members where !removed.contains(name) {
                arguments.append("\(fleet)/\(name)")
                if !plan.tested.contains(name) || offplatform.contains(name) { arguments += ["--without-tests", name.lowercased()] }
            }
            for name in command.untested + untested.sorted() where members.contains(name) { arguments += ["--without-tests", name.lowercased()] }
            for name in command.untraited where members.contains(name) { arguments += ["--without-traits", name.lowercased()] }
            if command.defaults { arguments.append("--default-traits") }
            let rule = Self.program(command.rule, running: CommandLine.arguments)
            let composed = "\(work)/composed"
            let log = "\(logs)/compose.log"
            var run: (status: Process.Status, text: Swift.String)
            var outages: [Sweep::Sweep.Attempt] = []
            for file in ["results", "crashes", "compile"] { Rule.Application.Sweep.remove("\(composed)/\(file).jsonl") }
            if let listing {
                try Rule.Application.Compose.make(composed)
                try Rule.Application.Compose.write(listing.list.resolved, at: "\(composed)/\(Rule.Application.Sweep.Pinned.resolved)")
            }
            while true {
                run = try await tool.run(
                    [rule, "codes", "compose"] + arguments
                        + ["--build", "--platform", platform, "--configuration", command.configuration, "--rounds", "\(command.rounds)", "--weigh", "--into", composed]
                        + (Self.jobs(after: outages).map { ["--jobs", "\($0)"] } ?? []),
                    shown: "rule codes compose --build (\(plan.members.count - removed.count) repositories)",
                    in: File.Directory(try Rule.Application.Compose.path(work)),
                    log: log,
                    timeout: .seconds(Self.share(of: remaining, building: plan.tested.count { !done.contains($0) }, least: least)),
                    silence: .seconds(command.silence),
                    watching: "\(composed)/logs"
                )
                guard let outage = Self.outage(run, verdicts: try Rule.Application.Sweep.lines("\(composed)/results.jsonl")) else { break }
                outages.append(outage)
                guard outages.count < Rule::Rule.Sweep.Outage.most, remaining > least else { break }
                if outage.detail.contains(Rule::Rule.Sweep.Outage.memory), plan.tested.count(where: { !done.contains($0) }) > 1 { break }
                print("the build failed by the \(outage.kind), not by a package; it runs again: \(outage.detail)")
                Rule.Application.Sweep.remove("\(composed)/results.jsonl")
            }
            if !outages.isEmpty {
                for name in plan.tested where !done.contains(name) { attempts[name, default: []] += outages }
            }
            for crash in try Rule.Application.Sweep.lines("\(composed)/crashes.jsonl") {
                attempts[Self.repository(of: Swift.String(crash["name"]), among: plan.members), default: []].append(
                    .init(kind: .crashed, detail: Swift.String(Swift.String(crash["detail"]).prefix(300)))
                )
            }
            for line in run.text.split(separator: "\n")
            where ["round", "layer", "built in", "added", "left out"].contains(where: { line.hasPrefix($0) }) || line.contains("repositories build") {
                print(line)
            }
            var rounds = 0
            do {
                rounds = try Rule.Application.Sweep.Graph.entries(of: "\(composed)/logs")
                    .filter { $0.hasPrefix("build-") && $0.hasSuffix(".log") }.count
            } catch {}
            let seconds = Swift.Int((Swift.ContinuousClock.now - started).components.seconds)
            let last = Swift.String(run.text.split(separator: "\n").suffix(1).joined().prefix(400))
            if case .signaled = run.status, Self.silent(run.text) {
                let line = Self.lastBuildLine(in: "\(composed)/logs") ?? last
                return .init(seconds: seconds, rounds: rounds, lost: "the build wrote no output for \(command.silence) s: \(line)")
            }
            if case .signaled = run.status {
                let reason = builds > 1 || !outages.isEmpty ? "the part's time ran out before its build ended: " : Built.overdue
                return .init(seconds: seconds, rounds: rounds, lost: "\(reason)\(last)")
            }
            let verdicts = try Rule.Application.Sweep.lines("\(composed)/results.jsonl")
            if case .exited(let code) = run.status, code > 1 || verdicts.isEmpty {
                let first = run.text.split(separator: "\n").first.map(Swift.String.init) ?? ""
                return .init(seconds: seconds, rounds: rounds, lost: "rule codes compose failed: \(first)")
            }
            let ended = verdicts.contains { Swift.String($0["state"]) == "green" }
            var lost: Swift.String?
            var apart: [Swift.String] = []
            for verdict in verdicts {
                let name = Self.repository(of: Swift.String(verdict["name"]), among: plan.members)
                guard let state = Sweep::Sweep.State(rawValue: Swift.String(verdict["state"])) else {
                    throw .configuration("rule codes compose gave \(name) a state no result has: \(Swift.String(verdict["state"]))")
                }
                let detail = Rule.Application.Sweep.Part.shortened(Swift.String(verdict["detail"]))
                switch state {
                case .green:
                    continue

                case .red:
                    if detail.hasPrefix("its tests do not ") { untested.insert(name) } else { removed.insert(name) }
                    say(name, .red, detail)

                case .notrun where detail.hasPrefix(Rule.Application.Compose.apart):
                    apart.append(name)

                case .notrun where ended || Self.isOwn(detail):
                    removed.insert(name)
                    say(name, .notrun, detail)

                case .notrun:
                    lost = lost ?? detail

                default:
                    removed.insert(name)
                    say(name, state, detail)
                }
            }
            print("build: \(lost == nil ? "yes" : "no") after \(rounds) builds, \(seconds) s")
            if lost == nil { try weigh(composed) }
            return .init(seconds: seconds, rounds: rounds, lost: lost, apart: apart)
        }

        static func program(_ stated: Swift.String, running arguments: [Swift.String]) -> Swift.String {
            stated.isEmpty ? arguments.first ?? "rule" : stated
        }

        static func share(of remaining: Swift.Int, building repositories: Swift.Int, least: Swift.Int) -> Swift.Int {
            repositories > 1 && remaining / 3 > least ? remaining / 3 * 2 : remaining
        }

        static func isOwn(_ detail: Swift.String) -> Swift.Bool {
            [Rule.Application.Compose.Reading.unreadable, Rule.Application.Compose.refused].contains(where: detail.contains)
        }

        static func jobs(after outages: [Sweep::Sweep.Attempt]) -> Swift.Int? {
            switch outages.count(where: { $0.detail.contains(Rule::Rule.Sweep.Outage.memory) }) {
            case 0: nil
            case 1: 2
            default: 1
            }
        }

        static func outage(_ run: (status: Process.Status, text: Swift.String), verdicts: [JSON]) -> Sweep::Sweep.Attempt? {
            var said = ""
            if case .exited(let code) = run.status, code > 1 || verdicts.isEmpty {
                said = run.text
            } else if !verdicts.isEmpty, verdicts.allSatisfy({ Swift.String($0["state"]) == "notrun" }) {
                said = Swift.String(verdicts[0]["detail"])
            } else if let killed = verdicts.first(where: {
                Swift.String($0["state"]) == "notrun" && Swift.String($0["detail"]).contains(Rule::Rule.Sweep.Outage.memory)
            }) {
                said = Swift.String(killed["detail"])
            }
            let signs = said.split(separator: "\n").compactMap { line in
                Rule::Rule.Sweep.Outage.kind(in: Swift.String(line)).map { Sweep::Sweep.Attempt(kind: $0, detail: Swift.String(line.prefix(300))) }
            }
            return signs.first { $0.kind == .machine } ?? signs.first
        }

        private mutating func weigh(_ composed: Swift.String) throws(Rule::Rule.Error) {
            let file = "\(composed)/compile.jsonl"
            guard File.System.Stat.exists(at: try Rule.Application.Compose.path(file)) else { return }
            let lines = try Self.measures(try Rule.Application.Sweep.lines(file), of: Swift.Set(plan.tested), at: heads)
            measures += lines.map { $0.json.serialize() + "\n" }.joined()
            try Rule.Application.Compose.write(measures, at: "\(work)/measures-\(plan.id).jsonl")
        }

        static func repository(of member: Swift.String, among repositories: some Swift.Sequence<Swift.String>) -> Swift.String {
            repositories.first { $0.lowercased() == member } ?? member
        }

        static func measures(_ compiled: [JSON], of tested: Swift.Set<Swift.String>, at heads: [Swift.String: Rule.Application.Sweep.Head]) throws(Rule::Rule.Error) -> [Sweep::Sweep.Measures] {
            var lines: [Sweep::Sweep.Measures] = []
            for line in compiled {
                let name = Self.repository(of: Swift.String(line["name"]), among: tested)
                guard tested.contains(name), let head = heads[name], let modules = line["modules"].array, !modules.isEmpty else { continue }
                var measures: [Sweep::Sweep.Measures.Measure] = []
                for module in modules {
                    guard let time = Swift.Int(module["milliseconds"]) else { throw .configuration("a module of \(name) has no compile time") }
                    measures.append(.init(suite: Swift.String(module["module"]), metric: "compile", value: Cardinal(UInt(clamping: time))))
                }
                lines.append(.init(owner: head.owner, name: name, sha: try head.commit(of: name), measures: measures))
            }
            return lines
        }

        static func lastBuildLine(in logs: Swift.String) -> Swift.String? {
            var entries: [Swift.String] = []
            do { entries = try Rule.Application.Sweep.Graph.entries(of: logs) } catch { return nil }
            let builds = entries.filter { $0.hasPrefix("build-") && $0.hasSuffix(".log") }
                .compactMap { name in Swift.Int(name.dropFirst(6).dropLast(4)).map { (number: $0, name: name) } }
            guard let newest = builds.max(by: { $0.number < $1.number })?.name else { return nil }
            var text = ""
            do { text = try Rule::Rule.Composition.text(at: try Rule.Application.Compose.path("\(logs)/\(newest)")) } catch { return nil }
            let line = Rule::Rule.Composition.Log.plain(text).split(separator: "\n").last { !$0.allSatisfy(\.isWhitespace) }
            return line.map { "\(newest): \(Rule.Application.Sweep.Part.shortened(Swift.String($0.prefix(400))))" }
        }
    }

    extension Rule.Application.Sweep.Part.Run.Built {
        static let overdue = "the build did not end before the part's deadline: "
    }
#endif
