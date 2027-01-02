#if Command
    internal import Test
    internal import Test_Mutation
    import Cardinal
    import File_System
    import Git
    import JSON
    import Package_Manager_Model
    import Process
    package import Fleet
    import Fleet_Composition
    import Fleet_Fork
    import Package_Manager_Syntax
    import Fleet_Sweep
    import SwiftParser
    import Sweep
    internal import Package

    extension Fleet.Application.Sweep.Part {
        struct Run {
            let command: Fleet.Application.Sweep.Part
            let work: Swift.String
            let platform: Swift.String
            let started: Swift.ContinuousClock.Instant
            let end: Swift.ContinuousClock.Instant
            let whole: [Swift.String]
            var plan: Fleet::Fleet.Composition.Plan.Part
            let heads: [Swift.String: Fleet.Application.Sweep.Head]
            let graph: [Swift.String: Fleet::Fleet.Composition.Plan.Node]
            let offplatform: Swift.Set<Swift.String>
            var tool: Fleet.Application.Compose
            var results: [Sweep::Sweep.Result] = []
            var done: Swift.Set<Swift.String> = []
            var removed: Swift.Set<Swift.String> = []
            var untested: Swift.Set<Swift.String> = []
            var measuring: Fleet.Application.Sweep.Measuring? = nil
            let listing: Fleet.Application.Sweep.Listing?
            var attempts: [Swift.String: [Sweep::Sweep.Attempt]] = [:]
            var unpassed: [Swift.String: [Sweep::Sweep.Unpassed]] = [:]
            var replaced: [Swift.String: [Swift.String]] = [:]
            var builds = 0
            var least = 300
            var now: @Sendable () -> Swift.ContinuousClock.Instant = { .now }
            var timing: Sweep::Sweep.Timing? = nil
            var measures = ""
            var lines: [Swift.String] = []

            init(_ command: Fleet.Application.Sweep.Part) throws(Fleet::Fleet.Error) {
                guard command.deadline > 0 else { throw .configuration("--deadline is at least 1 second, not \(command.deadline)") }
                self.started = .now
                let work = try Fleet.Application.Sweep.Part.absolute(command.work)
                self.work = work
                self.platform = command.platform.isEmpty ? Fleet.Application.Compose.platformName : command.platform
                let plan = Fleet::Fleet.Composition.Plan(json: try Fleet.Application.Sweep.read("\(work)/plan.json"))
                guard let part = plan.parts.first(where: { $0.id == command.part }) else {
                    throw .configuration("plan.json has no part \(command.part)")
                }
                self.plan = part
                self.command = command.allowed(repositories: part.tested.count)
                self.end = started + .seconds(self.command.deadline)
                self.whole = part.tested
                self.heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
                self.listing = try .init(in: work)
                var graph: [Swift.String: Fleet::Fleet.Composition.Plan.Node] = [:]
                for node in try Fleet.Application.Sweep.graph("\(work)/graph.json") { graph[node.name] = node }
                self.graph = graph
                let os = platform.hasPrefix("linux") ? "linux" : "apple"
                self.offplatform = Swift.Set(graph.values.filter { !$0.runs(on: os) }.map(\.name))
                self.tool = .init(platform: platform, configuration: command.configuration)
            }
        }
    }

    extension Fleet.Application.Sweep.Part {
        static func absolute(_ text: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String {
            try Fleet.Application.Compose.make(text)
            return try Fleet.Application.Conformances.absolute(text)
        }

        static func shortened(_ text: Swift.String) -> Swift.String {
            for marker in ["/fleet/", "/packages/"] {
                guard let range = text.firstRange(of: marker) else { continue }
                let before = text[..<range.lowerBound]
                let folder = before.reversed().prefix { $0 != " " && $0 != ":" }
                guard folder.last.map({ $0 == "/" }) ?? true else { continue }
                return Swift.String(before.dropLast(folder.count)) + Swift.String(text[range.upperBound...])
            }
            return text
        }
    }

    extension Fleet.Application.Sweep.Part.Run {
        mutating func test(fleet: Swift.String, logs: Swift.String) async throws(Fleet::Fleet.Error) {
            let composed = File.Directory(try Fleet.Application.Compose.path("\(work)/composed"))
            let asked = Swift.ContinuousClock.now
            let listing = try await tool.swift(
                ["test", "--skip-build"] + tool.configurationArguments + ["--list-tests"],
                in: composed,
                log: "\(logs)/list.txt",
                timeout: .seconds(command.listing),
                silence: .seconds(command.silence)
            )
            print("listing: \(listing.status) after \((Swift.ContinuousClock.now - asked).components.seconds) s")
            if case .signaled = listing.status {
                notrun(Self.silent(listing.text) ? "listing the tests wrote no output for \(command.silence) s" : "listing the tests did not end within \(command.listing) s")
                return
            }
            let listed = listing.text.split(separator: "\n").map(Swift.String.init)
            let modules = Swift.Set(
                listed.compactMap { line -> Swift.String? in
                    let module = line.prefix { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
                    return !module.isEmpty && line.dropFirst(module.count).hasPrefix(".") ? Swift.String(module) : nil
                }
            )
            var map: [(name: Swift.String, modules: [Swift.String])] = []
            var runners: [Swift.String: [Swift.String]] = [:]
            var forwarded: [Swift.String: [Swift.String: Swift.String]] = [:]
            let own = Self.declared(try Fleet.Application.Sweep.lines("\(work)/composed/tests.jsonl"), among: plan.tested)
            let named = Swift.Set(own.values.joined()).union(plan.tested.map { Package::Package.Module(of: Self.suite(of: $0)).name })
            for name in plan.tested where !done.contains(name) && !removed.contains(name) {
                if command.untested.contains(name) {
                    say(name, .excepted, "an exception of this platform leaves its tests out")
                    continue
                }
                let suite = Package::Package.Module(of: Self.suite(of: name)).name
                let runner = try await lines(of: name, in: composed, logs: logs)
                let found = Self.keys(
                    ((own[name] ?? []) + [suite]).filter(modules.contains),
                    listed: runner,
                    among: named
                )
                if found.contains(suite) { forwarded[name] = try Self.forwarded(by: suite, of: "\(fleet)/\(name)") }
                guard !found.isEmpty else {
                    let root = "\(fleet)/\(name)"
                    let proof: Fleet::Fleet.Sweep.Proof? =
                        if try !Self.declares(test: root) { .undeclared } else { try Self.absent(root, on: platform, traits: false) }
                    say(name, .green, "it builds; no test of it was found", proof: proof)
                    continue
                }
                runners[name] = runner
                map.append((name, found))
            }
            let groups = Self.groups(map, listed: listed, runners: runners, chunk: command.chunk)
            var entries: [(name: Swift.String, modules: [Swift.String], tests: [Swift.String], product: Swift.String?)] = []
            for group in groups {
                for entry in group.entries {
                    let tests = Self.lines(group.listed, of: entry.modules)
                    entries.append((entry.name, entry.modules, tests, group.product))
                    print("listed \(entry.name): \(tests.count) tests")
                }
            }
            var partial: Swift.Set<Swift.String> = []
            var reports: [Swift.String: [Swift.String]] = [:]
            var told: [Swift.String: Sweep::Sweep.Attempt] = [:]
            var texts: [Swift.String: Swift.String] = [:]
            var whole: Swift.Set<Swift.String> = []
            for (offset, group) in groups.enumerated() {
                let chunk = group.entries
                let number = offset + 1
                guard remaining > 60 else { break }
                let limit = Swift.min(command.chunkTimeout, remaining)
                let started = Swift.ContinuousClock.now
                let run = try await run(
                    Self.filters(chunk.flatMap(\.modules), listed: group.listed, limit: Self.argument),
                    listed: group.listed,
                    product: group.product,
                    log: "\(logs)/test-chunk-\(number)",
                    events: "\(logs)/events-\(number)",
                    in: composed,
                    timeout: limit
                )
                texts[group.product ?? "", default: ""] += run.text + "\n"
                print("chunk \(number): \(chunk.count) repositories, \(run.status) after \((Swift.ContinuousClock.now - started).components.seconds) s")
                reports[group.product ?? "", default: []] += run.reports
                if case .exited(code: 0) = run.status {
                    let expected = group.listed.count
                    if expected > 0, Fleet::Fleet.Composition.Log.tests(in: run.text) == expected,
                        Fleet::Fleet.Sweep.Proof(log: run.text) == .tests(ran: expected, passed: expected)
                    {
                        whole.formUnion(chunk.map(\.name))
                    }
                    continue
                }
                partial.formUnion(Self.cut(chunk, listed: group.listed, reports: run.reports))
                for (name, attempt) in try Self.told(by: run.text, among: chunk, listed: group.listed, fleet: fleet) { told[name] = attempt }
                if case .signaled = run.status, Self.silent(run.text), let test = run.hung,
                    let place = Self.place(of: test, among: chunk, listed: group.listed)
                {
                    told[place.name] = .init(kind: .limit, detail: "a test hangs: no output for \(command.silence) s after \(Self.short(test)) started", tests: [place.test])
                }
            }
            for entry in entries {
                let theirs = Swift.Set(entry.modules)
                let own = entry.tests
                let scope = entry.product ?? ""
                let written = reports[scope, default: []]
                let xunit = Fleet::Fleet.Sweep.XUnit(reports: written) { Self.key(of: Swift.String($0), among: theirs) }
                let names = forwarded[entry.name] ?? [:]
                unpassed[entry.name] = Self.unpassed(in: texts[scope, default: ""], reports: written, of: own, forwarded: names)
                let counts = entry.modules.compactMap { xunit.modules[$0] }
                let isWhole = counts.count == entry.modules.count
                if isWhole, counts.allSatisfy({ $0.failed == 0 }), !partial.contains(entry.name) {
                    let longest = counts.reduce(0) { Swift.max($0, $1.longest) }
                    say(entry.name, .green, "its tests pass", proof: .init(modules: counts), seconds: longest)
                } else if !isWhole, !own.isEmpty, whole.contains(entry.name) {
                    say(entry.name, .green, "its tests pass (its chunk's run, without a report)", proof: .tests(ran: own.count, passed: own.count))
                } else {
                    let messages = Swift.Dictionary(grouping: Fleet::Fleet.Sweep.XUnit.failures(in: written)) { Self.key(of: $0.suite, among: theirs) }
                    let failures = entry.modules.flatMap { messages[$0] ?? [] }
                    let first: Sweep::Sweep.Attempt =
                        if let message = failures.first {
                            .init(
                                kind: .failed,
                                detail: Swift.String("\(message.suite)/\(message.name): \(message.message)".prefix(300)),
                                tests: Swift.Set(failures.map { "\($0.suite)/\($0.name)" }).sorted(),
                                seconds: Cardinal(UInt(clamping: counts.reduce(0) { Swift.max($0, $1.longest) }))
                            )
                        } else {
                            told[entry.name] ?? .init(kind: .shared, detail: "the run it shared with others gave no result for it")
                        }
                    attempts[entry.name, default: []].append(first)
                    if !late {
                        let before = Fleet::Fleet.Sweep.XUnit.outcomes(in: written).filter {
                            theirs.contains(Self.key(of: Swift.String($0.key.prefix { $0 != "/" }), among: theirs))
                        }
                        try await alone(
                            entry.name,
                            modules: entry.modules,
                            listed: own,
                            product: entry.product,
                            forwarded: names,
                            after: first,
                            passed: before,
                            in: composed,
                            logs: logs
                        )
                    } else if first.kind == .limit {
                        say(entry.name, .red, first.detail)
                    } else {
                        say(entry.name, .notrun, "the part's time ran out before its tests ran alone")
                    }
                }
            }
        }

        mutating func alone(
            _ name: Swift.String,
            modules: [Swift.String],
            listed: [Swift.String],
            product: Swift.String?,
            forwarded: [Swift.String: Swift.String],
            after first: Sweep::Sweep.Attempt,
            passed before: [Swift.String: Swift.Bool],
            in composed: File.Directory,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) {
            let started = Swift.ContinuousClock.now
            let run = try await run(
                Self.filters(modules, listed: listed, limit: Self.argument),
                listed: listed,
                product: product,
                log: "\(logs)/test-\(name)",
                events: "\(logs)/events-\(name)",
                in: composed,
                timeout: command.alone
            )
            let count = Fleet::Fleet.Composition.Log.tests(in: run.text) ?? 0
            let seconds = Swift.Int((Swift.ContinuousClock.now - started).components.seconds)
            print("\(name) alone: \(run.status), \(count) tests, \(seconds) s")
            let reports = run.reports
            var left = Self.unpassed(in: run.text, reports: reports, of: listed, forwarded: forwarded)
            var ranApart: Swift.Bool?
            if heads[name]?.owner == Fleet::Fleet.forks, case .exited = run.status, Fleet::Fleet.Sweep.Reason(log: run.text).trap != nil {
                let found = try await apart(name, after: (run.text, reports), listed: listed, product: product, in: composed, logs: logs)
                left = Self.named(found.unpassed, forwarded: forwarded)
                ranApart = found.isWhole
            }
            unpassed[name] = left
            let second = Self.attempt((run.status, run.text), reports: reports, seconds: seconds, limit: command.alone, hung: run.hung)
            attempts[name]?.append(second)
            let unstable = Self.unstable(first: first, passed: before, second: second, passed: Fleet::Fleet.Sweep.XUnit.outcomes(in: reports))
            var excused: [Swift.String] = []
            if heads[name]?.owner == Fleet::Fleet.forks, case .exited(let code) = run.status {
                excused = Fleet.Application.Sweep.excused(
                    left,
                    apart: ranApart,
                    exit: code,
                    log: run.text,
                    stating: graph[name]?.differences ?? [],
                    on: platform
                )
            }
            if !excused.isEmpty { attempts[name] = attempts[name].map { Self.excused($0, excused, forwarded: forwarded) } }
            switch run.status {
            case _ where second.kind == .machine && Fleet::Fleet.Composition.Log.unstarted(in: run.text) != nil:
                say(name, .notrun, second.detail, tests: count, seconds: seconds, unstable: unstable)

            case .exited(let code) where Fleet::Fleet.Composition.Log.passed(exit: code, run.text):
                say(name, .green, Fleet::Fleet.Composition.Log.note("its tests pass", run.text), proof: .init(log: run.text), seconds: seconds, unstable: unstable)

            case .exited where !excused.isEmpty:
                let detail = Fleet::Fleet.Composition.Log.note(Fleet.Application.Sweep.excusing(excused), run.text)
                let proof =
                    ranApart == nil
                    ? Fleet::Fleet.Sweep.Proof(log: run.text)?.excusing(excused.count)
                    : Fleet::Fleet.Sweep.Proof.apart(listed: listed.count, unpassed: left, excused: excused.count)
                say(name, .green, detail, proof: proof, seconds: seconds, unstable: unstable)

            case .signaled where Self.silent(run.text):
                let test = run.hung.map { "after \(Self.short($0)) started" } ?? "and no test had started"
                say(name, .red, "a test hangs: no output for \(command.silence) s \(test)", tests: count, seconds: seconds, unstable: unstable)

            case _ where second.kind == .memory:
                say(name, .notrun, second.detail, tests: count, seconds: seconds, unstable: unstable)

            case .signaled:
                say(name, .red, "a test fails: its tests did not end within \(command.alone) s", tests: count, seconds: seconds, unstable: unstable)

            default:
                let named =
                    Fleet::Fleet.Sweep.Reason(log: run.text).text
                    ?? Fleet::Fleet.Composition.Log.failure(in: run.text).map(Fleet.Application.Sweep.Part.shortened)
                if named == nil {
                    let tail = Fleet::Fleet.Composition.Log.plain(run.text).split(separator: "\n").suffix(60)
                    print("\(name): the run names no failure; the end of its log:\n\(tail.joined(separator: "\n"))")
                }
                let first = named ?? "swift test ended with \(run.status): \(Fleet::Fleet.Composition.Log.unexplained(in: run.text))"
                say(name, .red, "a test fails: \(first)", tests: count, seconds: seconds, unstable: unstable)
            }
        }

        func apart(
            _ name: Swift.String,
            after whole: (text: Swift.String, reports: [Swift.String]),
            listed: [Swift.String],
            product: Swift.String?,
            in composed: File.Directory,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (unpassed: [Sweep::Sweep.Unpassed], isWhole: Swift.Bool) {
            try await Self.apart(
                after: whole,
                listed: listed,
                late: { late },
                run: { tests, number throws(Fleet::Fleet.Error) in
                    let run = try await run(
                        Self.filters(tests: tests, limit: Self.argument),
                        listed: tests,
                        product: product,
                        log: "\(logs)/test-\(name)-apart-\(number)",
                        events: "\(logs)/events-\(name)-apart-\(number)",
                        in: composed,
                        timeout: Swift.min(command.alone, remaining)
                    )
                    print("\(name) apart: \(run.status), \(tests.count) tests asked")
                    return (run.status, run.text, run.reports)
                }
            )
        }

        static func apart(
            after whole: (text: Swift.String, reports: [Swift.String]),
            listed: [Swift.String],
            late: () -> Swift.Bool,
            run: ([Swift.String], Swift.Int) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String, reports: [Swift.String])
        ) async throws(Fleet::Fleet.Error) -> (unpassed: [Sweep::Sweep.Unpassed], isWhole: Swift.Bool) {
            let listing = Fleet::Fleet.Fork.Oracle.Listing(tests: listed)
            var apart = Fleet::Fleet.Fork.Oracle.Apart(missing: listing.missing(in: whole.reports))
            var found = reported(in: whole.text, reports: whole.reports, of: listing)
            var number = 0
            while !late(), let part = apart.next {
                number += 1
                let run = try await run(part.tests, number)
                let trap = run.status == .exited(code: 0) ? nil : Fleet::Fleet.Sweep.Reason(log: run.text).trap ?? "swift test ended with \(run.status)"
                apart.take(reports: run.reports, trap: trap)
                found += reported(in: run.text, reports: run.reports, of: part)
            }
            let ended = listed.filter(apart.ends)
            let lost = Swift.Set(listing.missing(in: whole.reports + apart.reports).tests).subtracting(ended).sorted()
            let unended = Fleet::Fleet.Sweep.XUnit.failures(in: whole.reports + apart.reports).contains { $0.message == Fleet::Fleet.Sweep.XUnit.unended }
            found += ended.map { .init(test: $0, outcome: .failed, reason: "it ends the process of the tests") }
            found += lost.map { .init(test: $0, outcome: .failed, reason: "it gave no result") }
            return (found.sorted { $0.test < $1.test }, lost.isEmpty && (unended || !ended.isEmpty))
        }

        private static func reported(
            in log: Swift.String,
            reports: [Swift.String],
            of listing: Fleet::Fleet.Fork.Oracle.Listing
        ) -> [Sweep::Sweep.Unpassed] {
            let missing = Swift.Set(listing.missing(in: reports).tests)
            let measured = Fleet::Fleet.Fork.Oracle.Listing(tests: listing.tests.filter { !missing.contains($0) })
            let found = unpassed(in: log, reports: reports, of: listing.tests)
            let known = measured.known(among: found.map(\.test))
            return found.filter { known.contains($0.test) }
        }

        static func unpassed(
            in log: Swift.String,
            reports: [Swift.String],
            of listed: [Swift.String],
            forwarded: [Swift.String: Swift.String] = [:]
        ) -> [Sweep::Sweep.Unpassed] {
            let found = Fleet::Fleet.Sweep.Unpassed.tests(log: log, reports: reports, listed: listed)
            let known = Fleet::Fleet.Fork.Oracle.Listing(tests: listed).known(among: found.map(\.test))
            return named(found.filter { known.contains($0.test) }, forwarded: forwarded)
        }

        static func named(_ tests: [Sweep::Sweep.Unpassed], forwarded: [Swift.String: Swift.String]) -> [Sweep::Sweep.Unpassed] {
            tests.map { test in
                guard let slash = test.test.firstIndex(of: "/"), let own = forwarded[Swift.String(test.test[..<slash])] else { return test }
                return .init(test: own + test.test[slash...], outcome: test.outcome, reason: test.reason)
            }
        }

        static func excused(
            _ attempts: [Sweep::Sweep.Attempt],
            _ excused: [Swift.String],
            forwarded: [Swift.String: Swift.String]
        ) -> [Sweep::Sweep.Attempt] {
            let accepted = Swift.Set(excused)
            return attempts.map { attempt in
                let failed = (attempt.tests ?? []).map { test in
                    guard let slash = test.firstIndex(of: "/"), let own = forwarded[Swift.String(test[..<slash])] else { return test }
                    return own + test[slash...]
                }
                guard attempt.kind == .failed, !failed.isEmpty, accepted.isSuperset(of: failed) else { return attempt }
                return .init(kind: .passed, detail: "", seconds: attempt.seconds)
            }
        }

        static func forwarded(by suite: Swift.String, of checkout: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String: Swift.String] {
            let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(checkout)))
            let cases = try Fleet::Fleet.Composition([member]).cases(of: member)
            return Fleet::Fleet.Composition.forwarded(cases).reduce(into: [:]) { $0["\(suite).\($1.name)"] = "\($1.module).\($1.found.name)" }
        }

        static func suite(of repository: Swift.String) -> Swift.String {
            "\(Fleet::Fleet.Composition.Member.suite(of: .init(_unchecked: repository.lowercased())))"
        }

        static func key(of classname: Swift.String, among keys: Swift.Set<Swift.String>) -> Swift.String {
            let module = Swift.String(classname.prefix { $0 != "." })
            return keys.contains(module) ? module : classname
        }

        static func key(listed line: Swift.String, among keys: Swift.Set<Swift.String>) -> Swift.String {
            let suite = line.dropLast(Self.unquoted(line.reversed()).count).dropLast()
            return key(of: (suite.isEmpty ? line : Swift.String(suite)).split(separator: "/", omittingEmptySubsequences: false).joined(separator: "."), among: keys)
        }

        private static func alternative(_ key: Swift.String) -> Swift.String {
            escaped(key) + (key.contains(".") ? "/" : "\\.")
        }

        private static func escaped(_ name: Swift.String) -> Swift.String {
            var pattern = ""
            for character in name {
                if character == "." {
                    pattern += "[./]"
                    continue
                }
                if "\\^$|?*+()[]{}".contains(character) { pattern += "\\" }
                pattern.append(character)
            }
            return pattern
        }

        static var argument: Swift.Int { 64_000 }

        static func filters(_ keys: [Swift.String], listed: [Swift.String], limit: Swift.Int) -> [Swift.String] {
            let known = Swift.Set(keys)
            var tests: [Swift.String: [Swift.String]] = [:]
            for line in listed {
                let key = Self.key(listed: line, among: known)
                guard known.contains(key) else { continue }
                tests[key, default: []].append(line)
            }
            let limit = Cardinal(UInt(clamping: limit))
            func size(_ lines: some Swift.Sequence<Swift.String>) -> Cardinal {
                lines.reduce(.zero) { $0.add.saturating(Cardinal(UInt(clamping: $1.utf8.count))).add.saturating(.one) }
            }
            var pieces: [(pattern: Swift.String, size: Cardinal)] = []
            for key in keys {
                let lines = tests[key, default: []]
                guard size(lines) > limit else {
                    pieces.append((alternative(key), size(lines)))
                    continue
                }
                let suites = Swift.Dictionary(grouping: lines) { key.contains(".") ? $0 : Self.unquoted($0) }
                for (suite, lines) in suites.sorted(by: { $0.key < $1.key }) {
                    if size(lines) > limit {
                        pieces += lines.map { (escaped($0) + "(/|$)", size([$0])) }
                    } else {
                        pieces.append((escaped(suite) + "(/|$)", size(lines)))
                    }
                }
            }
            return batches(of: pieces, limit: limit)
        }

        static func filters(tests: [Swift.String], limit: Swift.Int) -> [Swift.String] {
            let pieces = tests.map { (pattern: escaped($0) + "(/|$)", size: Cardinal(UInt(clamping: $0.utf8.count)).add.saturating(.one)) }
            return batches(of: pieces, limit: Cardinal(UInt(clamping: limit)))
        }

        private static func batches(of pieces: [(pattern: Swift.String, size: Cardinal)], limit: Cardinal) -> [Swift.String] {
            var batches: [[Swift.String]] = []
            var batch: [Swift.String] = []
            var held = Cardinal.zero
            for piece in pieces {
                if !batch.isEmpty, held.add.saturating(piece.size) > limit {
                    batches.append(batch)
                    batch = []
                    held = .zero
                }
                batch.append(piece.pattern)
                held = held.add.saturating(piece.size)
            }
            batches.append(batch)
            return batches.map { "^(\($0.joined(separator: "|")))" }
        }

        private static func unquoted(_ line: some Swift.Collection<Swift.Character>) -> Swift.String {
            var quoted = false
            var word = ""
            for character in line {
                if character == "`" { quoted = !quoted }
                if character == "/", !quoted { break }
                word.append(character)
            }
            return word
        }

        static func cut(
            _ chunk: [(name: Swift.String, modules: [Swift.String])],
            listed: [Swift.String],
            reports: [Swift.String]
        ) -> [Swift.String] {
            chunk.filter { entry in
                !Fleet::Fleet.Fork.Oracle.Listing(tests: lines(listed, of: entry.modules)).missing(in: reports).tests.isEmpty
            }.map(\.name)
        }

        static func lines(_ listed: [Swift.String], of modules: [Swift.String]) -> [Swift.String] {
            let keys = Swift.Set(modules)
            return listed.filter { keys.contains(key(listed: $0, among: keys)) }
        }

        static func reports(events: Swift.String, log: Swift.String, listed: [Swift.String]) -> [Swift.String] {
            let swiftTesting = Fleet::Fleet.Sweep.XUnit.report(of: events)
            var reports = swiftTesting.map { [$0] } ?? []
            if swiftTesting != nil || !listed.contains(where: { $0.hasSuffix(")") }),
                let xctest = Fleet::Fleet.Sweep.XUnit.report(ofXCTest: log, listed: listed)
            {
                reports.append(xctest)
            }
            return reports
        }

        static func declared(_ lines: [JSON], among names: [Swift.String]) -> [Swift.String: [Swift.String]] {
            var declared: [Swift.String: [Swift.String]] = [:]
            for line in lines {
                declared[repository(of: Swift.String(line["name"]), among: names)] = (line["modules"].array ?? []).map { Swift.String($0) }
            }
            return declared
        }

        func run(
            _ filters: [Swift.String],
            listed: [Swift.String],
            product: Swift.String?,
            log: Swift.String,
            events: Swift.String,
            in composed: File.Directory,
            timeout: Swift.Int
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String, reports: [Swift.String], hung: Swift.String?) {
            let end = Swift.ContinuousClock.now + .seconds(timeout)
            var status = Process.Status.exited(code: 0)
            var texts: [Swift.String] = []
            var reports: [Swift.String] = []
            var hung: Swift.String?
            for (index, filter) in filters.enumerated() {
                let suffix = index == 0 ? "" : "-\(index + 1)"
                let file = "\(events)\(suffix).jsonl"
                let run = try await tool.swift(
                    ["test", "--skip-build"] + tool.configurationArguments + Self.selection(of: product, filter: filter)
                        + Fleet.Application.Test.events(at: file),
                    in: composed,
                    log: "\(log)\(suffix).log",
                    timeout: .seconds(Self.seconds(until: end)),
                    silence: .seconds(command.silence),
                    watching: file
                )
                texts.append(run.text)
                var stream = ""
                do { stream = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(file)) } catch {}
                reports += Self.reports(events: stream, log: run.text, listed: listed)
                if status == .exited(code: 0) { status = run.status }
                if case .signaled = run.status {
                    status = run.status
                    hung = Fleet::Fleet.Fork.Oracle.Hang.running(in: stream).first ?? Self.started(in: run.text)
                    break
                }
            }
            return (status, texts.joined(separator: "\n"), reports, hung)
        }

        func lines(of name: Swift.String, in composed: File.Directory, logs: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            try await tool.listed(
                by: Self.suite(of: name),
                in: composed,
                log: "\(logs)/list-\(name).txt",
                timeout: .seconds(command.listing),
                silence: .seconds(command.silence)
            )
        }

        static func selection(of product: Swift.String?, filter: Swift.String) -> [Swift.String] {
            (product.map { ["--test-product", $0] } ?? []) + ["--filter", filter] + Fleet.Application.Test.bound()
        }

        static func groups(
            _ map: [(name: Swift.String, modules: [Swift.String])],
            listed: [Swift.String],
            runners: [Swift.String: [Swift.String]],
            chunk: Swift.Int
        ) -> [Group] {
            var shared: Swift.Set<Swift.String> = []
            for (index, first) in map.enumerated() {
                for second in map.dropFirst(index + 1) where overlap(first.modules, second.modules) {
                    shared.insert(first.name)
                    shared.insert(second.name)
                }
            }
            let common = map.filter { !shared.contains($0.name) }
            let size = chunk > 0 ? chunk : 1
            var groups: [Group] = []
            var waiting = Swift.ArraySlice(common)
            while !waiting.isEmpty {
                let entries = Swift.Array(waiting.prefix(size))
                waiting = waiting.dropFirst(size)
                groups.append(.init(entries: entries, product: nil, listed: lines(listed, of: entries.flatMap(\.modules))))
            }
            for entry in map where shared.contains(entry.name) {
                let theirs = lines(runners[entry.name, default: []], of: entry.modules)
                let known = Swift.Set(theirs)
                let others = lines(listed, of: entry.modules).filter { !known.contains($0) }
                groups.append(.init(entries: [entry], product: suite(of: entry.name), listed: others + theirs))
            }
            return groups
        }

        private static func overlap(_ first: [Swift.String], _ second: [Swift.String]) -> Swift.Bool {
            first.contains { one in
                second.contains { other in one == other || one.hasPrefix("\(other).") || other.hasPrefix("\(one).") }
            }
        }

        static func keys(_ modules: [Swift.String], listed: [Swift.String], among named: Swift.Set<Swift.String>) -> [Swift.String] {
            modules + Swift.Set(listed.map { key(listed: $0, among: named) }).subtracting(named).sorted()
        }

        static func attempt(
            _ run: (status: Process.Status, text: Swift.String),
            reports: [Swift.String],
            seconds: Swift.Int,
            limit: Swift.Int,
            hung: Swift.String? = nil
        ) -> Sweep::Sweep.Attempt {
            let took = Cardinal(UInt(clamping: seconds))
            switch run.status {
            case .exited(let code) where Fleet::Fleet.Composition.Log.passed(exit: code, run.text):
                return .init(kind: .passed, detail: "", seconds: took)

            case .signaled where !silent(run.text) && limit > 5 && seconds < limit - 5:
                return .init(kind: .memory, detail: "its tests were killed after \(seconds) s while they ran alone; they may have run out of memory", seconds: took)

            case .signaled:
                let test = (hung ?? started(in: run.text)).map(Self.short)
                let detail = "its tests reached a time limit while they ran alone\(test.map { ", after \($0) started" } ?? "")"
                return .init(kind: .limit, detail: detail, tests: test.map { [$0] }, seconds: took)

            default:
                let failures = Fleet::Fleet.Sweep.XUnit.failures(in: reports)
                if failures.isEmpty, !Fleet::Fleet.Composition.Log.failed(in: run.text), let line = Fleet::Fleet.Composition.Log.unstarted(in: run.text) {
                    return .init(kind: .machine, detail: "the test runner did not start: \(line)", seconds: took)
                }
                if failures.isEmpty, Fleet::Fleet.Sweep.Outage.killed(in: run.text) {
                    return .init(kind: .memory, detail: "its tests were killed while they ran alone; they may have run out of memory", seconds: took)
                }
                let reason = Fleet::Fleet.Sweep.Reason(log: run.text)
                let tests = failures.isEmpty ? reason.failed : Swift.Set(failures.map { "\($0.suite)/\($0.name)" }).sorted()
                let detail =
                    failures.first.map { "\($0.suite)/\($0.name): \($0.message)" } ?? reason.trap ?? Fleet::Fleet.Composition.Log.failure(in: run.text)
                    ?? "\(run.status): \(Fleet::Fleet.Composition.Log.unexplained(in: run.text))"
                return .init(kind: .failed, detail: Swift.String(detail.prefix(300)), tests: tests.isEmpty ? nil : tests, seconds: took)
            }
        }

        static func unstable(
            first: Sweep::Sweep.Attempt,
            passed before: [Swift.String: Swift.Bool],
            second: Sweep::Sweep.Attempt,
            passed after: [Swift.String: Swift.Bool]
        ) -> [Swift.String] {
            let failed = first.tests ?? []
            if second.kind == .passed { return failed }
            let again = failed.filter { after[$0] == true }
            let anew = (second.tests ?? []).filter { before[$0] == true }
            return Swift.Set(again + anew).sorted()
        }

        static func told(
            by log: Swift.String,
            among chunk: [(name: Swift.String, modules: [Swift.String])],
            listed: [Swift.String],
            fleet: Swift.String
        ) throws(Fleet::Fleet.Error) -> [Swift.String: Sweep::Sweep.Attempt] {
            let reason = Fleet::Fleet.Sweep.Reason(log: log)
            var tests = reason.failed.map { (test: $0, detail: reason.issues.first { [test = $0] in $0.contains(test) } ?? "\($0) failed") }
            if let trap = reason.trap {
                let named = try Self.named(by: [trap[...]], among: chunk.map(\.name), fleet: fleet)
                tests += reason.running.filter { test in
                    reason.running.count == 1 || place(of: test, among: chunk, listed: listed).map { named.contains($0.name) } == true
                }.map { ($0, trap) }
            }
            var told: [Swift.String: Sweep::Sweep.Attempt] = [:]
            for (test, detail) in tests {
                guard let place = place(of: test, among: chunk, listed: listed) else { continue }
                var attempt = told[place.name] ?? .init(kind: .failed, detail: Swift.String(detail.prefix(300)), tests: [])
                if attempt.tests?.contains(place.test) == false { attempt.tests?.append(place.test) }
                told[place.name] = attempt
            }
            return told
        }

        static func declares(test root: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Bool {
            for manifest in ["\(root)/Package.swift", "\(root)/Tests/Package.swift"] {
                let path = try Fleet.Application.Compose.path(manifest)
                guard File.System.Stat.exists(at: path) else { continue }
                if try Fleet::Fleet.Composition.text(at: path).contains("testTarget") { return true }
            }
            return false
        }

        static func absent(_ root: Swift.String, on platform: Swift.String, traits: Swift.Bool) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.Proof? {
            let system = platform.hasPrefix("linux") ? "Linux" : platform.hasPrefix("macos") ? "macOS" : platform == "windows" ? "Windows" : nil
            guard let system else { return nil }
            let manifest = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(root)/Package.swift"))
            let graph = Package.Manifest.Declaration(tree: Parser.parse(source: manifest))
            var flags = ["DEBUG": true]
            let other = Test::Test.Mutation.Platform(system: system)
            if traits {
                let enabled = graph.defaultTraits
                for trait in graph.traits where trait != "default" { flags[trait] = enabled.contains(trait) }
            }
            let own = Test::Test.Mutation.Platform(system: system, flags: flags)
            var isDeclared = false
            var elsewhere = true
            for target in graph.targets where target.kind == .test {
                guard let folder = target.folder, File(try Fleet.Application.Compose.path("\(root)/\(folder)")).stat.isDirectory else { return nil }
                for (_, text) in try Fleet.Application.Fork.Own.sources(of: root, under: "\(folder)") {
                    let tests = own.tests(in: text)
                    guard tests.compiled == 0 else { return nil }
                    if tests.declared > 0 { isDeclared = true }
                    if other.tests(in: text).compiled > 0 { elsewhere = false }
                }
            }
            guard isDeclared else { return nil }
            return elsewhere ? .elsewhere : .gated
        }

        static func silent(_ text: Swift.String) -> Swift.Bool {
            text.contains(Fleet.Application.Compose.silent)
        }

        static func short(_ test: Swift.String) -> Swift.String {
            guard test.hasSuffix(")") else { return test }
            let plain = test.prefix { $0 != "`" }
            let name = plain.reversed().prefix { $0 != "/" }
            return Swift.String(test.dropFirst(plain.dropLast(name.count).count))
        }

        static func started(in text: Swift.String) -> Swift.String? {
            for line in Fleet::Fleet.Composition.Log.plain(text).split(separator: "\n").reversed() {
                if let test = Self.word(in: line, from: "Test Case '", to: "' started") { return test }
                if !line.contains("Suite "), let test = Self.word(in: line, from: "Test ", to: " started.") { return test }
            }
            return nil
        }

        private static func word(in line: Swift.Substring, from open: Swift.String, to close: Swift.String) -> Swift.String? {
            guard let start = line.firstRange(of: open) else { return nil }
            let rest = line[start.upperBound...]
            guard let end = rest.firstRange(of: close) else { return nil }
            return Swift.String(rest[..<end.lowerBound])
        }

        static func place(
            of test: Swift.String,
            among chunk: [(name: Swift.String, modules: [Swift.String])],
            listed: [Swift.String]
        ) -> (name: Swift.String, test: Swift.String)? {
            let direct = chunk.filter { $0.modules.contains(Self.key(listed: test, among: Swift.Set(chunk.flatMap(\.modules)))) }
            if listed.contains(test), direct.count == 1 { return (direct[0].name, test) }
            var name = test
            if name.hasPrefix("-[") && name.hasSuffix("]") {
                name = name.dropFirst(2).dropLast().split(separator: " ").joined(separator: ".")
            }
            let parts = name.split(separator: ".").suffix(2)
            let key = parts.count == 2 && !name.hasSuffix(")") ? parts.joined(separator: "/") : "/\(name)"
            var owners: Swift.Set<Swift.String> = []
            var lines: Swift.Set<Swift.String> = []
            let keys = Swift.Set(chunk.flatMap(\.modules))
            for line in listed where line.hasSuffix(key) || line.hasSuffix(".\(key)") {
                let module = Self.key(listed: line, among: keys)
                for entry in chunk where entry.modules.contains(module) {
                    owners.insert(entry.name)
                    lines.insert(line)
                }
            }
            guard let owner = owners.first, owners.count == 1 else { return nil }
            return (owner, lines.count == 1 ? lines.joined() : test)
        }

        static func named(by failures: [Swift.Substring], among names: [Swift.String], fleet: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Set<Swift.String> {
            var named: Swift.Set<Swift.String> = []
            var files: Swift.Set<Swift.String> = []
            for line in failures {
                let folders = line.split(separator: "/")
                for (folder, name) in zip(folders, folders.dropFirst())
                where ["fleet", "packages"].contains(folder.split(separator: " ").last) {
                    named.insert(Swift.String(name))
                }
                if let range = line.firstRange(of: " at ") {
                    let file = line[range.upperBound...].prefix { $0 != ":" }
                    if file.hasSuffix(".swift"), !file.contains("/") { files.insert(Swift.String(file)) }
                }
            }
            for name in names where !files.isEmpty && !named.contains(name) {
                let sources = try Fleet.Application.Fork.Own.paths(of: "\(fleet)/\(name)", under: "Tests")
                if sources.contains(where: { files.contains(Swift.String($0.reversed().prefix { $0 != "/" }.reversed())) }) { named.insert(name) }
            }
            return named.intersection(names)
        }
    }

    extension Fleet.Application.Sweep.Part.Run {

        var late: Swift.Bool { now() >= end }

        var remaining: Swift.Int {
            Self.seconds(from: now(), until: end)
        }

        static func seconds(from now: Swift.ContinuousClock.Instant = .now, until end: Swift.ContinuousClock.Instant) -> Swift.Int {
            Swift.max(1, (end - now).whole)
        }

        mutating func say(
            _ name: Swift.String,
            _ state: Sweep::Sweep.State,
            _ detail: Swift.String,
            proof: Fleet::Fleet.Sweep.Proof? = nil,
            tests: Swift.Int? = nil,
            seconds: Swift.Int? = nil,
            unstable: [Swift.String] = []
        ) {
            guard !done.contains(name), whole.contains(name) else { return }
            done.insert(name)
            let detail = detail + Self.note(replaced: replaced[name] ?? [])
            if attempts[name]?.last.map({ $0.kind == .crashed || $0.kind.isOutside }) != false {
                if state == .green {
                    attempts[name, default: []].append(.init(kind: .passed, detail: "", seconds: seconds.map { Cardinal(UInt(clamping: $0)) }))
                } else if state == .red {
                    let kind: Sweep::Sweep.Attempt.Kind = detail.contains(Fleet::Fleet.Composition.Failure.crash) ? .crashed : .failed
                    attempts[name, default: []].append(.init(kind: kind, detail: Swift.String(detail.prefix(300))))
                }
            }
            let result = Sweep::Sweep.Result(
                name: name,
                owner: heads[name]?.owner ?? Fleet.organization,
                sha: heads[name].flatMap { Git.Object.ID(rawValue: $0.sha) },
                state: state,
                detail: detail,
                part: plan.id,
                platform: platform,
                tests: tests.map { Cardinal(UInt(clamping: $0)) },
                testing: seconds.map { Cardinal(UInt(clamping: $0)) },
                attempts: attempts[name]
            ).proved(by: proof).unstable(unstable).naming(unpassed[name] ?? [])
            results.append(result)
            print("\(result.state) \(name) \(result.detail.prefix(200))")
        }

        func dependents(of name: Swift.String) -> [Swift.String] {
            let members = Swift.Set(plan.members)
            var found: Swift.Set<Swift.String> = []
            var queue = [name]
            while let next = queue.popLast() {
                for member in members where graph[member]?.dependencies.contains(next) == true && !found.contains(member) {
                    found.insert(member)
                    queue.append(member)
                }
            }
            return found.sorted()
        }

        mutating func remove(_ name: Swift.String, because reason: Swift.String) {
            removed.insert(name)
            for dependent in dependents(of: name) {
                removed.insert(dependent)
                say(dependent, .notbuilt, "it depends on \(name): \(reason)")
            }
        }

        mutating func notrun(_ reason: Swift.String) {
            notrun(reason, of: plan.tested)
        }

        mutating func notrun(_ reason: Swift.String, of names: [Swift.String]) {
            for name in names { say(name, .notrun, reason) }
        }

        mutating func go() async throws(Fleet::Fleet.Error) {
            let logs = "\(work)/logs"
            try Fleet.Application.Compose.make(logs)
            let version = try await tool.swift(["--version"], in: File.Directory(try Fleet.Application.Compose.path(work)), log: "\(logs)/swift.txt")
            let measuring = Fleet.Application.Sweep.Measuring(graph: graph, version: version.text, machine: command.image)
            self.measuring = measuring
            let toolchain = Sweep::Sweep.Toolchain(part: plan.id, swift: measuring.compiler, image: command.image)
            try Fleet.Application.Compose.write(try toolchain.written().serialize() + "\n", at: "\(work)/toolchain-\(plan.id).json")
            let fleet = "\(work)/fleet"
            let failed = await Fleet.Application.Sweep.fetch(plan.members, heads: heads, into: fleet)
            for failure in failed {
                print("fetch failed: \(failure.name): \(failure.error)")
                attempts[failure.name] = Fleet.Application.Sweep.unfetched(failure.error)
                say(failure.name, .notrun, "its checkout could not be fetched at the sweep's head")
                remove(failure.name, because: "its checkout could not be fetched")
            }
            for name in plan.members where heads[name]?.isUnreadable == true {
                removed.insert(name)
                attempts[name] = [.init(kind: .failed, detail: Fleet::Fleet.Sweep.Outage.beyond)]
                say(name, .notrun, Fleet::Fleet.Sweep.Outage.beyond)
            }
            let renames = Fleet.Application.Sweep.renames(in: heads)
            for name in plan.members where !failed.contains(where: { $0.name == name }) {
                do throws(Fleet::Fleet.Error) {
                    try Fleet.Application.Sweep.Form.apply(to: "\(fleet)/\(name)", renames: renames)
                } catch {
                    print("release form failed: \(name): \(error)")
                    say(name, .notrun, "its release form could not be derived")
                    remove(name, because: "its release form could not be derived")
                }
            }
            let fetched = plan.members.filter { !removed.contains($0) }.compactMap { name in heads[name].map { "\($0.owner)/\(name)" } }
            let mirrors = Fleet.Application.Sweep.Package.Run.mirrors(fetched, in: fleet).serialize() + "\n"
            try Fleet.Application.Compose.write(mirrors, at: "\(work)/mirrors.json")
            tool.mirrors = try Fleet.Application.Compose.path("\(work)/mirrors.json")
            do throws(Fleet::Fleet.Error) {
                try await divide(fleet: fleet, logs: logs)
            } catch {
                notrun("the part stopped: \(error)", of: whole)
                try record()
                throw error
            }
            try record()
        }

        mutating func divide(fleet: Swift.String, logs: Swift.String) async throws(Fleet::Fleet.Error) {
            var parts = [plan]
            while !parts.isEmpty {
                plan = parts.removeFirst()
                parts = try await measure(fleet: fleet, logs: logs) + parts
                try measured()
            }
        }

        private mutating func measure(fleet: Swift.String, logs: Swift.String) async throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Composition.Plan.Part] {
            builds += 1
            let logs = builds == 1 ? logs : "\(logs)/\(builds)"
            if builds > 1 {
                Fleet.Application.Sweep.remove(logs)
                try Fleet.Application.Compose.make(logs)
                try Self.move("\(work)/composed/logs", to: "\(logs)/before")
                print("build \(builds) of the part: \(plan.tested.count) repositories tested, \(plan.members.count) members")
            }
            let division = Fleet::Fleet.Composition.Plan.Division(nodes: graph)
            for node in plan.tested.compactMap({ graph[$0] }) where offplatform.contains(node.name) {
                say(node.name, .offplatform, "its inventory row names platforms \(node.platforms.joined(separator: ",")), not \(platform.hasPrefix("linux") ? "linux" : "apple")")
            }
            guard remaining > least else {
                notrun("the part's time ran out before its build could start")
                return []
            }
            let built = try await build(fleet: fleet, logs: logs)
            if let reason = built.lost {
                let halves = remaining > least ? division.halves(of: plan, without: done).sorted { $0.files < $1.files } : []
                if halves.isEmpty { notrun(Self.verdictless(reason, among: plan.tested.count { !done.contains($0) })) } else { print("the part is divided: \(reason)") }
                return halves
            }
            let alone = plan.tested.count == 1 ? plan.tested.first : nil
            let apart = built.apart.filter { !done.contains($0) }
            plan.tested.removeAll(where: apart.contains)
            let tests = Swift.ContinuousClock.now
            try await test(fleet: fleet, logs: logs)
            let seconds = Swift.Int((Swift.ContinuousClock.now - tests).components.seconds)
            print("tests: \(seconds) s")
            try time(built, tests: seconds)
            if let alone { took(built.seconds &+ seconds, alone) }
            guard !apart.isEmpty, remaining > least else {
                notrun("\(Fleet.Application.Compose.apart), and the part's time ran out before it was built apart", of: apart)
                return []
            }
            return [division.part(plan.id, testing: apart)]
        }

        mutating func took(_ seconds: Swift.Int, _ name: Swift.String) {
            for index in results.indices where results[index].name == name {
                results[index].seconds = Cardinal(UInt(clamping: seconds))
            }
        }

        static func verdictless(_ reason: Swift.String, among repositories: Swift.Int) -> Swift.String {
            guard repositories > 1, reason.hasPrefix(Built.overdue) else { return reason }
            return "\(Built.overdue)the part's time ran out on one build of \(repositories) repositories: \(reason.dropFirst(Built.overdue.count))"
        }

        static func move(_ folder: Swift.String, to place: Swift.String) throws(Fleet::Fleet.Error) {
            let from = try Fleet.Application.Compose.path(folder)
            guard File(from).stat.isDirectory else { return }
            let target = try Fleet.Application.Compose.path(place)
            do throws(File.System.Move.Error) {
                try File.System.Move.move(from: from, to: target)
            } catch {
                throw .filesystem("cannot move \(folder) to \(place): \(error)")
            }
        }

        private mutating func time(_ built: Built, tests: Swift.Int) throws(Fleet::Fleet.Error) {
            let next = Sweep::Sweep.Timing(
                part: plan.id,
                build: Cardinal(UInt(clamping: built.seconds)).add.saturating(timing?.build ?? .zero),
                rounds: Cardinal(UInt(clamping: built.rounds)).add.saturating(timing?.rounds ?? .zero),
                test: Cardinal(UInt(clamping: tests)).add.saturating(timing?.test ?? .zero)
            )
            timing = next
            let text = try next.written().serialize() + "\n"
            try Fleet.Application.Compose.write(text, at: "\(work)/timing.json")
            try Fleet.Application.Compose.write(text, at: "\(work)/timing-\(plan.id).json")
        }

        private mutating func measured() throws(Fleet::Fleet.Error) {
            let check = Fleet.Application.Sweep.Measuring.check(
                .tests,
                Fleet.Application.Sweep.Measuring.settings(
                    platform: platform,
                    configuration: command.configuration,
                    defaults: command.defaults,
                    untraited: command.untraited
                )
            )
            let shard = try measuring.flatMap { measuring throws(Fleet::Fleet.Error) in
                try Fleet.Application.Sweep.Listing.Shard(in: work, id: plan.id, measuring: measuring, kinds: [])
            }
            for result in results.dropFirst(lines.count) {
                var result = result
                result.measurement = measuring?.measurement(
                    of: result.name,
                    check: check,
                    roots: ["\(work)/composed"],
                    checkouts: "\(work)/composed/.build/checkouts"
                )
                try shard?.keep(result, platform: platform, check: check)
                lines.append(try result.written().serialize() + "\n")
            }
        }

        mutating func record() throws(Fleet::Fleet.Error) {
            try measured()
            try Fleet.Application.Compose.write(lines.joined(), at: "\(work)/results.jsonl")
            try Fleet.Application.Compose.write(lines.joined(), at: "\(work)/results-\(plan.id).jsonl")
        }
    }
#endif
