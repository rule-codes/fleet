#if Command
    internal import Cardinal
    internal import Tagged
    internal import Text
    import Test
    import Test_Apple_Stream
    import Test_Coverage
    import Test_Mutation
    internal import Source
    internal import Source_Identity
    import Async_Fanout
    import Console
    import File_System
    import Git
    import JSON
    import Path
    import Package_Manager_Model
    import Fleet
    import Fleet_Coverage
    import Fleet_Limits
    import Fleet_Reason

    extension Fleet.Application.Break {
        struct Trial {
            let root: Swift.String
            let build: Swift.String
            let bodies: Swift.Bool
            let manifest: Swift.String
            let sources: [Swift.String: Swift.String]
            let tests: [Swift.String]
            let libraries: [Test::Test.Coverage.Export.Library]
            var unread: [Unmeasured] = []
            var exported: Swift.Bool = false
            var changes: Test::Test.Mutation.Changes? = nil
            var reasons: [Fleet::Fleet.Reason] = []
            var part: Fleet.Application.Break.Narrowed? = nil
            var files: [Swift.String] = []
            var most = 0
            var record: Swift.String? = nil
            var apart = longest
        }
    }

    extension Fleet.Application.Break.Trial {
        typealias Regions = (all: [Test::Test.Coverage.Region], unrun: [Test::Test.Coverage.Region], processor: Fleet.Application.Break.Spent)
        typealias Unmeasured = (target: Swift.String, reason: Swift.String)
        typealias Unrun = (found: [Test::Test.Mutation.Unrun], judged: Fleet::Fleet.Reason.Judged)
        typealias Runner = (path: Swift.String, place: Swift.String, skipped: [Test::Test.Apple.Stream.Function], seconds: Swift.Int, capped: Swift.Bool)

        init(root: Swift.String, build: Swift.String, bodies: Swift.Bool, exported: Swift.Bool = false) async throws(Fleet::Fleet.Error) {
            let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/Package.swift"))
            let graph = try await Fleet.Application.Break.Graph.of(root)
            let read = try Self.read(graph.code.map { ("\($0.name)", Fleet.Application.Break.Graph.path(of: $0)) }, in: root)
            var tests: [Swift.String] = []
            for file in try Fleet.Application.Allocations.swiftFiles(under: "\(root)/Tests") where !file.contains("/.build/") {
                tests.append(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file)))
            }
            self.init(
                root: root,
                build: build,
                bodies: bodies,
                manifest: text,
                sources: read.sources,
                tests: tests,
                libraries: read.libraries,
                unread: read.unread
            )
            self.exported = exported
        }

        private static func read(
            _ targets: [(target: Swift.String, path: Swift.String)],
            in root: Swift.String
        ) throws(Fleet::Fleet.Error) -> (libraries: [Test::Test.Coverage.Export.Library], sources: [Swift.String: Swift.String], unread: [Unmeasured]) {
            var libraries: [Test::Test.Coverage.Export.Library] = []
            var sources: [Swift.String: Swift.String] = [:]
            var unread: [Unmeasured] = []
            for target in targets {
                let files = try Fleet.Application.Allocations.swiftFiles(under: "\(root)/\(target.path)")
                if files.isEmpty {
                    unread.append((target.target, "\(target.path) holds no Swift file"))
                } else {
                    libraries.append((target.target, "\(root)/\(target.path)"))
                }
                for file in files {
                    let relative = Swift.String(file.dropFirst(root.count + 1))
                    guard let path = Path::Path(checking: relative), !Fleet::Fleet.Coverage.isGenerated(path) else { continue }
                    sources[relative] = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                }
            }
            return (libraries, sources, unread)
        }

        func narrowed(to wanted: [Swift.String]) async throws(Fleet::Fleet.Error) -> Self {
            let nested = File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/Tests/Package.swift"))
            let part = try Fleet.Application.Break.Narrowed(
                to: wanted,
                root: try await Fleet.Application.Break.Graph.of(root),
                nested: nested ? try await Fleet.Application.Break.Graph.of("\(root)/Tests") : nil
            )
            let (libraries, sources, unread) = try Self.read(part.targets, in: root)
            guard !sources.isEmpty else { throw .unmeasured("\(wanted.joined(separator: ", ")) has no Swift file") }
            Console.Output.error("rule codes break: only \(part.targets.map(\.target).joined(separator: ", ")), with the tests of \(part.tests.joined(separator: ", "))\n")
            return .init(
                root: root,
                build: build,
                bodies: bodies,
                manifest: manifest,
                sources: sources,
                tests: tests,
                libraries: libraries,
                unread: unread,
                exported: exported,
                changes: changes,
                reasons: reasons,
                part: part
            )
        }

        func holds(_ reason: Fleet::Fleet.Reason) -> Swift.Bool {
            part?.targets.contains { reason.place.name.hasPrefix("\($0.path)/") } ?? true
        }

        var copy: Swift.String { "\(build)/break/\(Fleet.Application.Allocations.basename(root))" }

        func changes(since commit: Swift.String) async throws(Fleet::Fleet.Error) -> Test::Test.Mutation.Changes {
            func git(_ arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String {
                let run = try await Fleet.Application.Sweep.Lint.run(["git", "-C", root, "-c", "core.quotepath=false"] + arguments + ["--", "."])
                guard run.code == 0 else { throw .unmeasured("cannot compare the checkout with \(commit): \(run.err)") }
                return run.out
            }
            let diff = try await git(["diff", "--merge-base", "--no-color", "--no-ext-diff", "--relative", "-U0", commit])
            let untracked = try await git(["ls-files", "--others", "--exclude-standard"])
            return .init(diff: diff, untracked: untracked.split(separator: "\n").map(Swift.String.init))
        }

        func narrowed(_ regions: Regions) -> Regions {
            guard let changes else { return regions }
            let unrun = regions.unrun.filter { changes.holds($0.file, $0.start.line, through: $0.end.line) }
            return (regions.all, unrun, regions.processor)
        }

        func unrun(_ regions: Regions) -> Unrun {
            let found = Test::Test.Mutation.Unrun.outermost(regions.unrun, in: sources)
            let judged = Fleet::Fleet.Reason.Judged(reasons.filter { $0.claim == .unreachable }, at: Swift.Set(found.map(\.identity)))
            let shown = found.filter { changes?.holds($0.region.file, $0.region.start.line, through: $0.region.end.line) ?? true }
            return (shown, judged)
        }

        func regions() async throws(Fleet::Fleet.Error) -> Regions {
            if part != nil { try await prepare(copy) }
            let place = part == nil ? root : copy
            let (exports, failed, output, processor) = try await Fleet.Application.Coverage.exports(
                manifest: manifest,
                root: place,
                build: part == nil ? build : "\(copy)/.build/coverage",
                forked: Fleet::Fleet.Repository.forked(at: root),
                only: part?.suites,
                holding: libraries.map { Swift.String($0.directory.dropFirst(root.count + 1)) }
            )
            guard failed == 0 else {
                let ending = Fleet.Application.Break.Ending(code: failed, output: output)
                throw .unmeasured("\(ending.said)\(ending.isKilled ? "," : "") before anything is broken:\n\(Self.tail(output))")
            }
            guard !exports.isEmpty else { throw .unmeasured("the tests gave no coverage record") }
            let export = Test::Test.Coverage.Export(exports)
            let libraries = libraries.map { (target: $0.target, directory: "\(place)\($0.directory.dropFirst(root.count))") }
            let mangled = export.functions(root: place, libraries: libraries).map(\.mangled)
            let excepted = Test::Test.Coverage.Demangling.exceptions(try await Fleet.Application.Coverage.demangled(mangled, ["--expand"]))
            let all = export.regions(
                root: place,
                libraries: libraries,
                excepting: Swift.Set(excepted.keys),
                uncounted: sources.mapValues { .init(source: $0) },
                judging: { !Fleet::Fleet.Coverage.isGenerated($0) }
            )
            let unrecordable = sources.mapValues { Test::Test.Coverage.Unrecordable(source: $0) }
            let judged = all.filter { region in
                unrecordable[region.file.description].map { $0.exception(line: region.start.line, column: region.start.column) == nil } ?? false
            }
            return (judged, judged.filter { $0.count == 0 }, processor)
        }

        func unmeasured(_ regions: Regions) throws(Fleet::Fleet.Error) -> [Unmeasured] {
            let measured = Swift.Set(regions.all.map { module(of: $0.file.description) })
            let platform = Test::Test.Mutation.Platform(manifest: manifest, system: "Linux")
            let silent = Swift.Dictionary(grouping: sources) { module(of: $0.key) }.filter { target, files in
                !measured.contains(target) && files.contains { platform.runs($0.value) }
            }
            let unmeasured = (unread + silent.keys.map { ($0, "the tests are built without its code") }).sorted { $0.target < $1.target }
            guard !regions.all.isEmpty || unmeasured.isEmpty else {
                throw .unmeasured("no code of the package was measured: \(unmeasured.map { "\($0.target) (\($0.reason))" }.joined(separator: ", "))")
            }
            return unmeasured
        }

        private static let marks: Swift.Set<Swift.String> = ["CPU.Secret.mark", "CPU.Secret.release"]

        func read() -> [(file: Path::Path, source: Test::Test.Mutation.Source)] {
            let modules = Swift.Dictionary(grouping: sources) { module(of: $0.key) }
            let uses = modules.mapValues { Test::Test.Mutation.Uses($0.map(\.value) + tests) }
            let platform = Test::Test.Mutation.Platform(manifest: manifest, system: "Linux")
            return sources.sorted { $0.key < $1.key }.compactMap { entry in
                Path::Path(checking: entry.key).map { file in
                    let own = uses[module(of: entry.key)]
                    return (file: file, source: Test::Test.Mutation.Source(entry.value, file: file, uses: own, platform: platform, leaving: Self.marks))
                }
            }
        }

        func module(of file: Swift.String) -> Swift.String {
            libraries.filter { "\(root)/\(file)".hasPrefix("\($0.directory)/") }.max { $0.directory.count < $1.directory.count }?.target ?? ""
        }

        func tried(_ regions: [Test::Test.Coverage.Region]) async throws(Fleet::Fleet.Error) -> Fleet.Application.Break.Outcome {
            let copy = copy
            let read = read()
            let every = read.flatMap(\.source.mutations)
            let found = every.filter { candidate in
                (candidate.kind == .body) == bodies && (!exported || candidate.isPublic) && (changes.map(candidate.isOn) ?? true)
                    && (files.isEmpty || files.contains(candidate.file.description))
            }
            var left = Test::Test.Mutation.chosen(found, in: regions).enumerated().reduce(into: [Swift.Int: Test::Test.Mutation]()) { $0[$1.offset] = $1.element }
            var outcome = Fleet.Application.Break.Outcome()
            outcome.breaks = left.count
            outcome.judged = .init(reasons.filter { $0.claim == .unnoticeable }, at: Swift.Set(every.map(\.identity)))
            outcome.answered = every.filter { outcome.judged.reason(at: $0.identity) != nil }
            outcome.shared = Fleet.Application.Reasons.shared(every.map(\.identity))
            var record: Fleet.Application.Break.Record?
            if let file = self.record { record = try .init(at: file) }
            let keys = Fleet.Application.Break.Record.keys(every)
            var known: [Swift.Int: Verdict] = [:]
            for (number, candidate) in left { known[number] = keys[candidate].flatMap { record?.verdicts[$0] } }
            let fresh = left.keys.filter { known[$0] == nil }.sorted()
            if most > 0 {
                for number in fresh.dropFirst(most) { left.removeValue(forKey: number) }
                outcome.waiting = Swift.max(0, fresh.count - most)
            }
            var todo = left.filter { known[$0.key] == nil }
            var verdicts = known
            func keep(_ judged: [(number: Swift.Int, verdict: Verdict)]) throws(Fleet::Fleet.Error) {
                try record?.add(judged.compactMap { entry in left[entry.number].flatMap { keys[$0] }.map { ($0, entry.verdict) } })
            }
            outcome.tried = left.count
            if !todo.isEmpty {
                try await prepare(copy)
                let release = try await built(todo, read, in: copy, .release)
                outcome.builds = release.builds
                outcome.building = release.processor
                outcome.refused = release.refused.named.sorted().compactMap { todo.removeValue(forKey: $0) }
                outcome.beside = release.refused.beside.sorted().compactMap { todo.removeValue(forKey: $0) }
                for number in release.refused.named.union(release.refused.beside) { left.removeValue(forKey: number) }
                outcome.tried = left.count
            }
            if !todo.isEmpty {
                let spent = try seconds()
                if spent.seconds > Swift.Double(apart) {
                    try await grouped(todo, read, spent.files, into: &outcome, verdicts: &verdicts, keeping: keep)
                } else {
                    try await whole(todo, read, into: &outcome, verdicts: &verdicts)
                    var tried: [(number: Swift.Int, verdict: Verdict)] = []
                    for number in todo.keys.sorted() {
                        if let verdict = verdicts[number] { tried.append((number, verdict)) }
                    }
                    try keep(tried)
                }
            }
            for (number, candidate) in left.sorted(by: { $0.key < $1.key }) {
                switch verdicts[number] {
                case .noticed: outcome.noticed += 1
                case .stopped: outcome.stopped += 1

                case .unnoticed, nil:
                    if let reason = outcome.judged.reason(at: candidate.identity) {
                        outcome.reasoned.append((candidate, reason.text))
                    } else if outcome.failure != nil {
                        outcome.untried.append(candidate)
                    } else {
                        outcome.unnoticed.append(candidate)
                    }
                }
            }
            return outcome
        }

        private func whole(
            _ breaks: [Swift.Int: Test::Test.Mutation],
            _ read: [(file: Path::Path, source: Test::Test.Mutation.Source)],
            into outcome: inout Fleet.Application.Break.Outcome,
            verdicts: inout [Swift.Int: Verdict]
        ) async throws(Fleet::Fleet.Error) {
            let debug = try await built(breaks, read, in: copy, .debug)
            outcome.debug.builds = debug.builds
            outcome.debug.building = debug.processor
            let ready = try await limited(try runners(in: copy, .debug), in: copy, .debug)
            let first = try await judged(breaks, try await limited(try runners(in: copy, .release), in: copy, .release), in: copy, .release)
            outcome.running = first.processor
            outcome.unsteady = first.unsteady.map { ($0, .release) }
            outcome.switched = first.switched.map { ($0, .release) }
            let missed = breaks.filter { first.verdicts[$0.key] == .unnoticed }
            for (number, verdict) in first.verdicts { verdicts[number] = verdict }
            guard !missed.isEmpty else { return }
            do throws(Fleet::Fleet.Error) {
                let second = try await judged(missed.filter { !debug.refused.named.contains($0.key) && !debug.refused.beside.contains($0.key) }, ready, in: copy, .debug)
                outcome.debug.running = second.processor
                outcome.unsteady += second.unsteady.map { ($0, .debug) }
                outcome.switched += second.switched.map { ($0, .debug) }
                outcome.debug.noticed = second.verdicts.count { $0.value != .unnoticed }
                verdicts.merge(second.verdicts) { $1 }
            } catch {
                outcome.failure = error
            }
        }

        private func grouped(
            _ breaks: [Swift.Int: Test::Test.Mutation],
            _ read: [(file: Path::Path, source: Test::Test.Mutation.Source)],
            _ files: [Swift.String],
            into outcome: inout Fleet.Application.Break.Outcome,
            verdicts: inout [Swift.Int: Verdict],
            keeping keep: ([(number: Swift.Int, verdict: Verdict)]) throws(Fleet::Fleet.Error) -> Void
        ) async throws(Fleet::Fleet.Error) {
            Console.Output.error("rule codes break: the tests take more than \(apart) seconds; each change is tried with the tests of its file first\n")
            let ordered = breaks.sorted { $0.key < $1.key }.map { (number: $0.key, found: $0.value) }
            let first = try await judged(ordered, files, try runners(in: copy, .release), in: copy, wholly: true) { judged throws(Fleet::Fleet.Error) in
                try keep(judged.filter { $0.verdict != .unnoticed })
            }
            outcome.unsteady = first.unsteady.map { ($0, .release) }
            outcome.running = first.processor
            for (number, verdict) in first.verdicts { verdicts[number] = verdict }
            let missed = breaks.filter { first.verdicts[$0.key] == .unnoticed }
            guard !missed.isEmpty else { return }
            do throws(Fleet::Fleet.Error) {
                let debug = try await built(missed, read, in: copy, .debug)
                outcome.debug.builds = debug.builds
                outcome.debug.building = debug.processor
                let remaining = missed.filter { !debug.refused.named.contains($0.key) && !debug.refused.beside.contains($0.key) }
                    .sorted { $0.key < $1.key }.map { (number: $0.key, found: $0.value) }
                let second = try await judged(remaining, files, try runners(in: copy, .debug), in: copy, wholly: false) { _ in }
                outcome.unsteady += second.unsteady.map { ($0, .debug) }
                outcome.debug.running = second.processor
                outcome.debug.noticed = second.verdicts.count { $0.value != .unnoticed }
                verdicts.merge(second.verdicts) { $1 }
                try keep(missed.keys.sorted().compactMap { number in verdicts[number].map { (number, $0) } })
            } catch {
                outcome.failure = error
            }
        }

        typealias Built = (refused: Test::Test.Mutation.Refused, builds: Swift.Int, processor: Fleet.Application.Break.Spent)

        private func built(
            _ breaks: [Swift.Int: Test::Test.Mutation],
            _ read: [(file: Path::Path, source: Test::Test.Mutation.Source)],
            in copy: Swift.String,
            _ configuration: Fleet.Application.Test.Limits.Configuration
        ) async throws(Fleet::Fleet.Error) -> Built {
            var left = breaks
            var refused: Test::Test.Mutation.Refused = ([], [])
            var builds: [Fleet.Application.Break.Spent] = []
            while true {
                let byFile = Dictionary(grouping: left, by: \.value.file)
                for (file, source) in read {
                    let own = (byFile[file] ?? []).reduce(into: [Swift.Int: Test::Test.Mutation]()) { $0[$1.key] = $1.value }
                    try Fleet.Application.Compose.write(source.written(own), at: "\(copy)/\(file)")
                }
                let compiled = try await compile(copy, configuration)
                builds.append(compiled.processor)
                if compiled.code == 0 { return (refused, builds.count, builds.reduce(.zero, +)) }
                let ending = Fleet.Application.Break.Ending(code: compiled.code, output: compiled.output)
                guard !ending.isKilled else { throw .unmeasured("\(ending.said), in the \(configuration.rawValue) copy:\n\(Self.tail(compiled.output))") }
                let found = Test::Test.Mutation.refused(compiled.output, root: copy, mutations: left)
                guard !found.named.isEmpty || !found.beside.isEmpty else { throw .unmeasured("the broken copy does not build, and no break is the cause:\n\(Self.tail(compiled.output))") }
                refused.named.formUnion(found.named)
                refused.beside.formUnion(found.beside)
                for number in found.named.union(found.beside) { left.removeValue(forKey: number) }
            }
        }

        func prepare(_ copy: Swift.String, isSwitched: Swift.Bool = true) async throws(Fleet::Fleet.Error) {
            try Fleet.Application.Compose.make(copy)
            let script = """
                built=$(realpath -m --relative-to="$1" "$3") || exit 1
                [ "$built" != . ] || built=break
                find "$2" -mindepth 1 -maxdepth 1 ! -name .build -exec rm -rf {} + &&
                tar -C "$1" --exclude=.build --exclude=.git --anchored --no-wildcards --exclude="./$built" -cf - . | tar -C "$2" -xf -
                """
            let copied = try await Fleet.Application.Sweep.Lint.run(["bash", "-o", "pipefail", "-c", script, "bash", root, copy, build])
            guard copied.code == 0 else { throw .filesystem("cannot copy the package to \(copy): \(copied.err)") }
            try Fleet.Application.Compose.write(Test::Test.Mutation.Switch.manifest(manifest) + (part?.cuts["."] ?? ""), at: "\(copy)/Package.swift")
            if let cut = part?.cuts["Tests"] {
                let tests = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/Tests/Package.swift"))
                try Fleet.Application.Compose.write(tests + cut, at: "\(copy)/Tests/Package.swift")
            }
            for library in libraries where isSwitched {
                let directory = library.directory.dropFirst(root.count)
                try Fleet.Application.Compose.write(Test::Test.Mutation.Switch.source, at: "\(copy)\(directory)/\(Test::Test.Mutation.Switch.file)")
            }
        }

        private var directories: [Swift.String] {
            get throws(Fleet::Fleet.Error) {
                let nested = File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/Tests/Package.swift"))
                return Fleet.Application.Coverage.suites(manifest: manifest, nested: nested, build: "").map(\.package).filter { part?.suites.contains($0) ?? true }
            }
        }

        func compile(
            _ copy: Swift.String,
            _ configuration: Fleet.Application.Test.Limits.Configuration
        ) async throws(Fleet::Fleet.Error) -> (code: Swift.Int, output: Swift.String, processor: Fleet.Application.Break.Spent) {
            var processor = Fleet.Application.Break.Spent.zero
            for directory in try directories {
                let command = ["swift"] + configuration.build + ["--package-path", "\(copy)/\(directory)"]
                try Fleet.Application.Test.Limits.clear(built: "\(copy)/\(directory)/.build", configuration)
                let built = try await Fleet.Application.Break.Timed.run(command, times: "\(copy)/times")
                processor += built.processor
                guard built.code == 0 else { return (built.code, built.output, processor) }
            }
            return (0, "", processor)
        }

        func runners(
            in copy: Swift.String,
            _ configuration: Fleet.Application.Test.Limits.Configuration
        ) throws(Fleet::Fleet.Error) -> [Runner] {
            var runners: [Runner] = []
            for directory in try directories {
                let limits = Fleet.Application.Test.Limits(root: copy, json: false, runaway: 0)
                let built = try limits.runners(in: directory, configuration).filter { part?.tests.contains($0.target) ?? true }
                runners += built.map { ($0.path, "\(copy)/\(directory)", [], Fleet::Fleet.Limits.runaway, false) }
            }
            guard !runners.isEmpty else { throw .unmeasured("the build wrote no test runner; breaks are tried on Linux") }
            return runners
        }

        private func judged(
            _ breaks: [Swift.Int: Test::Test.Mutation],
            _ limited: [Runner],
            in copy: Swift.String,
            _ configuration: Fleet.Application.Test.Limits.Configuration
        ) async throws(Fleet::Fleet.Error) -> Judged {
            let kept = try await Fleet.Application.Break.Kept(copy)
            let (runners, switched) = try await steady(limited, in: copy, configuration)
            let unsteady = runners.flatMap(\.skipped).filter { !switched.contains($0) }
            let start = Swift.ContinuousClock.now
            let longest = runners.map(\.seconds).reduce(Fleet::Fleet.Limits.runaway, Swift.max)
            let whole = try await Self.run(nil, runners, seconds: longest, clock: Self.clock(beside: longest), times: "\(copy)/times")
            guard whole.verdict == .unnoticed else { throw .unmeasured("the tests fail in the \(configuration.rawValue) copy with every break switched off") }
            var processor = whole.processor
            var verdicts: [Swift.Int: Fleet.Application.Break.Verdict] = [:]
            let seconds = 2 + 5 * whole.processor.seconds
            let clock = try Self.clock(after: start.duration(to: .now))
            let ordered = breaks.sorted { $0.key < $1.key }
            let runs: [Swift.Result<Run, Fleet::Fleet.Error>] = await Async.Fanout(jobs: 4).map(ordered) { entry in
                do throws(Fleet::Fleet.Error) {
                    return .success(try await Self.run(entry.key, runners, seconds: seconds, clock: clock, times: "\(copy)/times-\(entry.key)"))
                } catch {
                    return .failure(error)
                }
            }
            for (entry, result) in zip(ordered, runs) {
                let run: Run
                switch result {
                case .success(let value): run = value
                case .failure(let error): throw error
                }
                processor += run.processor
                verdicts[entry.key] = run.verdict
            }
            guard try await !kept.isWhole() else { return (verdicts, processor, unsteady, switched) }
            let damaged = try await Self.run(nil, runners, seconds: longest, clock: Self.clock(beside: longest), times: "\(copy)/times")
            processor += damaged.processor
            try await kept.restore()
            if damaged.verdict != .unnoticed {
                Console.Output.error(
                    "rule codes break: a break made a test change the files of the \(configuration.rawValue) copy; each noticed break is tried again, one at a time, in a whole copy\n"
                )
                for entry in ordered where verdicts[entry.key] != .unnoticed {
                    let run = try await Self.run(entry.key, runners, seconds: seconds, clock: clock, times: "\(copy)/times-\(entry.key)")
                    processor += run.processor
                    verdicts[entry.key] = run.verdict
                    if try await !kept.isWhole() { try await kept.restore() }
                }
            }
            return (verdicts, processor, unsteady, switched)
        }

        typealias Judged = (
            verdicts: [Swift.Int: Fleet.Application.Break.Verdict], processor: Fleet.Application.Break.Spent, unsteady: [Test::Test.Apple.Stream.Function], switched: [Test::Test.Apple.Stream.Function]
        )

        typealias Run = (verdict: Fleet.Application.Break.Verdict, processor: Fleet.Application.Break.Spent)

        static func run(
            _ number: Swift.Int?,
            _ runners: [Runner],
            seconds: Swift.Int,
            clock: Swift.Int,
            times: Swift.String,
            events: Swift.String? = nil,
            selected: [Swift.String] = []
        ) async throws(Fleet::Fleet.Error) -> Run {
            defer { Fleet.Application.Sweep.remove(times) }
            var processor = Fleet.Application.Break.Spent.zero
            for runner in runners {
                var program: [Swift.String] =
                    [
                        "bash", "-c", Self.share, "bash", "\(runner.capped ? Self.shares : 0)", "env", "-C", runner.place, "\(Test::Test.Mutation.Switch.variable)=\(number.map { "\($0)" } ?? "")",
                        "timeout", "-k", "1", "\(clock)",
                    ]
                    + [runner.path, "--testing-library", "swift-testing", "--no-parallel"]
                program += runner.skipped.flatMap { ["--skip", $0.filter] }
                program += events.map { Fleet.Application.Test.events(at: $0) } ?? []
                program += selected
                let ended = try await Fleet.Application.Break.Timed.run(
                    program,
                    script: Fleet.Application.Test.Limits.script(shown: false),
                    limits: ["\(seconds)"],
                    times: times,
                    contained: true
                )
                processor += ended.processor
                let verdict = Fleet.Application.Break.Verdict(code: ended.code)
                if verdict != .unnoticed { return (verdict, processor) }
            }
            return (.unnoticed, processor)
        }

        static func tail(_ output: Swift.String) -> Swift.String {
            let lines = output.split(separator: "\n")
            let errors = lines.filter { $0.contains("error:") }
            return (errors.isEmpty ? lines.suffix(20) : errors.prefix(20)).joined(separator: "\n")
        }
    }

    extension Fleet.Application.Break.Trial {
        static func pushed(_ unnoticed: [Test::Test.Mutation]) -> [Swift.String] {
            unnoticed.map { "\($0.file):\($0.position.line): \($0.change)" }
                + ["\(unnoticed.count) \(unnoticed.count == 1 ? "change" : "changes") on changed lines that no test notices"]
        }

        private func tell(_ line: Swift.String) {
            if changes == nil { print(line) } else { Console.Output.error("\(line)\n") }
        }

        static func untouched(_ files: [Swift.String]) -> Swift.String {
            "nothing was broken, since the changed lines of \(files.joined(separator: ", ")) hold nothing to break that a test runs"
        }

        func show(_ regions: Regions, _ unrun: Unrun, _ unmeasured: [Unmeasured], json: Swift.Bool) {
            for (target, reason) in unmeasured { Console.Output.error("rule codes break: \(target) is not measured: \(reason)\n") }
            let shared = Fleet.Application.Reasons.shared(unrun.found.map(\.identity))
            for stretch in unrun.found {
                let region = stretch.region
                let reason = unrun.judged.reason(at: stretch.identity)
                let state = reason == nil ? "unrun" : "reasoned"
                if json {
                    let head = Fleet.Application.Reasons.place(
                        "break",
                        list: state,
                        at: stretch.identity,
                        file: region.file.description,
                        line: Swift.Int(clamping: region.start.line.underlying),
                        code: stretch.text,
                        shared: shared
                    )
                    print(
                        JSON.object(
                            head + [
                                ("kind", .string("unrun")), ("column", .number(Swift.Int(bitPattern: region.start.column))), ("last line", .number(Swift.Int(clamping: region.end.line.underlying))),
                                ("last column", .number(Swift.Int(bitPattern: region.end.column))), ("recorded", .string(unrun.judged.said(at: stretch.identity))),
                            ]
                        ).serialize()
                    )
                } else {
                    let place = "\(region.file):\(region.start.line):\(region.start.column)-\(region.end.line):\(region.end.column)"
                    tell("\(state)\t\(place)\t\(stretch.text.prefix(80))\t\(stretch.identity.name)\t\(stretch.identity.digest)\t\(unrun.judged.said(at: stretch.identity))")
                }
            }
            let reasoned = unrun.found.count { unrun.judged.reason(at: $0.identity) != nil }
            if json {
                print(
                    JSON.object([
                        ("stretches", .number(regions.all.count)), ("unrun", .number(regions.unrun.count)), ("outermost", .number(unrun.found.count)),
                        ("unrun with a reason", .number(reasoned)),
                        ("coverage processor", .number(regions.processor.milliseconds)), ("targets not measured", .array(unmeasured.map { .string($0.target) })),
                    ]).serialize()
                )
            } else {
                tell(
                    "\(regions.unrun.count) of \(regions.all.count) stretches never ran, \(unrun.found.count) of them not inside another, \(reasoned) of those with a reason that counts; the build and run with coverage used \(regions.processor.spelled) of processor time"
                )
                if !unmeasured.isEmpty { tell("not measured, and in none of these numbers: \(unmeasured.map(\.target).joined(separator: ", "))") }
            }
        }

        static func lists(_ unrun: Unrun) -> [Swift.String] {
            unrun.found.map { unrun.judged.reason(at: $0.identity) == nil ? "unrun" : "reasoned" }
        }

        func show(unrun: Unrun, json: Swift.Bool) {
            if json {
                for line in Fleet.Application.Reasons.refused(unrun.judged, json: true) { print(line) }
                print(JSON.object(Fleet.Application.Reasons.closing(Self.lists(unrun), unrun.judged)).serialize())
            } else {
                for line in Fleet.Application.Reasons.lines(unrun.judged, json: false) { tell(line) }
            }
        }

        private func printed(_ found: Test::Test.Mutation, list: Swift.String, _ outcome: Fleet.Application.Break.Outcome, _ more: [(Swift.String, JSON)]) {
            let text = sources[found.file.description].flatMap { source in
                source.split(separator: "\n", omittingEmptySubsequences: false).dropFirst(Swift.max(0, Swift.Int(clamping: found.position.line.underlying) - 1)).first
            }
            let head = Fleet.Application.Reasons.place(
                "break",
                list: list,
                at: found.identity,
                file: found.file.description,
                line: Swift.Int(clamping: found.position.line.underlying),
                code: Swift.String((text ?? "").drop(while: \.isWhitespace)),
                shared: outcome.shared
            )
            print(JSON.object(head + [("kind", .string(found.kind.spelled)), ("column", .number(Swift.Int(bitPattern: found.position.column))), ("change", .string(found.change))] + more).serialize())
        }

        func show(_ outcome: Fleet.Application.Break.Outcome, unrun: Unrun? = nil, json: Swift.Bool) {
            var lists = unrun.map(Self.lists) ?? []
            var listed: Swift.Set<Source::Source.Identity> = []
            for (state, breaks) in [("unnoticed", outcome.unnoticed), ("not tried in debug", outcome.untried), ("not measured", outcome.beside), ("refused", json ? outcome.refused : [])] {
                for found in breaks {
                    if json {
                        lists.append(state)
                        listed.insert(found.identity)
                        printed(found, list: state, outcome, [("recorded", .string(outcome.judged.said(at: found.identity)))])
                    } else {
                        tell("\(state)\t\(found.file):\(found.position.line)\t\(found.change)\t\(found.identity.name)\t\(found.identity.digest)\t\(outcome.judged.said(at: found.identity))")
                    }
                }
            }
            for (found, reason) in outcome.reasoned {
                if json {
                    lists.append("reasoned")
                    listed.insert(found.identity)
                    printed(found, list: "reasoned", outcome, [("reason", .string(reason))])
                } else {
                    tell("reasoned\t\(found.file):\(found.position.line)\t\(found.change)\t\(reason)")
                }
            }
            if json {
                for found in outcome.answered where listed.insert(found.identity).inserted {
                    lists.append("answered")
                    printed(found, list: "answered", outcome, [("reason", .string(outcome.judged.reason(at: found.identity)?.text ?? ""))])
                }
            }
            for (test, configuration) in outcome.unsteady {
                if json {
                    print(
                        JSON.object([
                            ("state", .string("unsteady test")), ("test", .string(test.id)), ("build", .string(configuration.rawValue)),
                        ]).serialize()
                    )
                } else {
                    tell("unsteady test\t\(test.name)\tfails now and then in the \(configuration.rawValue) build with nothing broken; it was left out")
                }
            }
            for (test, configuration) in outcome.switched {
                if json {
                    print(
                        JSON.object([
                            ("state", .string("test of the plain build")), ("test", .string(test.id)), ("build", .string(configuration.rawValue)),
                        ]).serialize()
                    )
                } else {
                    tell("test of the plain build\t\(test.name)\tpasses in the \(configuration.rawValue) build of the package and fails with the switches of the breaks in it; it was left out")
                }
            }
            for line in json ? Fleet.Application.Reasons.refused(outcome.judged, json: true) : Fleet.Application.Reasons.lines(outcome.judged, json: false) {
                if json { print(line) } else { tell(line) }
            }
            let untouched = outcome.breaks == 0 ? changes?.sources ?? [] : []
            if json {
                print(
                    JSON.object(
                        [
                            ("breaks", .number(outcome.breaks)), ("refused", .number(outcome.refused.count)), ("tried", .number(outcome.tried)),
                            ("noticed", .number(outcome.noticed)), ("stopped", .number(outcome.stopped)), ("unnoticed", .number(outcome.unnoticed.count)),
                            ("reasoned", .number(outcome.reasoned.count)),
                            ("builds", .number(outcome.builds)), ("build processor", .number(outcome.building.milliseconds)),
                            ("run processor", .number(outcome.running.milliseconds)),
                            ("noticed in debug", .number(outcome.debug.noticed)), ("debug builds", .number(outcome.debug.builds)),
                            ("debug build processor", .number(outcome.debug.building.milliseconds)),
                            ("debug run processor", .number(outcome.debug.running.milliseconds)),
                            ("targets not measured", .array(outcome.unmeasured.map { .string($0) })), ("changed with nothing to break", .array(untouched.map { .string($0) })),
                            ("not tried in debug", .number(outcome.untried.count)), ("not measured", .number(outcome.beside.count)),
                        ] + (outcome.waiting > 0 ? [("not judged yet", .number(outcome.waiting))] : [])
                            + Fleet.Application.Reasons.closing(lists, outcome.judged)
                    ).serialize()
                )
            } else {
                tell(
                    "\(outcome.breaks) breaks: \(outcome.refused.count) refused by the compiler, \(outcome.noticed) noticed, \(outcome.stopped) stopped by a limit, \(outcome.unnoticed.count) unnoticed, \(outcome.reasoned.count) with a reason that counts; \(outcome.builds) builds used \(outcome.building.spelled) of processor time, the runs \(outcome.running.spelled); \(outcome.debug.noticed) were noticed only in a debug build, which used \((outcome.debug.building + outcome.debug.running).spelled)"
                )
                if !outcome.beside.isEmpty { tell("\(outcome.beside.count) more were not measured: their declaration does not build with them, and no single one is the cause") }
                if !outcome.untried.isEmpty {
                    tell("\(outcome.untried.count) more were noticed by no test in the release build and not tried in a debug build")
                }
                if outcome.waiting > 0 { tell("\(outcome.waiting) more are not judged yet; a run with the same --record takes the next ones") }
                if !untouched.isEmpty {
                    print(Self.untouched(untouched))
                } else if changes != nil, outcome.failure == nil {
                    for line in Self.pushed(outcome.unnoticed) { print(line) }
                }
            }
        }
    }
#endif
