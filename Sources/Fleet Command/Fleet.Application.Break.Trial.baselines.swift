#if Command
    import Test
    import Test_Apple_Stream
    import Test_Mutation
    import Async_Fanout
    import Console
    import File_System
    import Git
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Break.Trial {
        typealias Verdict = Fleet.Application.Break.Verdict
        typealias Group = (file: Swift.String, runners: [Runner], clock: Swift.Int, seconds: Swift.Int)

        static let baselines = 3

        static func filter(_ file: Swift.String) -> [Swift.String] {
            ["--filter", "/" + file.map { #"\^$.|?*+()[]{}/"#.contains($0) ? "\\\($0)" : "\($0)" }.joined() + ":"]
        }

        static func ordered(_ groups: [Swift.String], for source: Swift.String) -> (own: [Swift.String], rest: [Swift.String]) {
            let stem = Swift.String((source.split(separator: "/").last ?? "").dropLast(".swift".count))
            let own = groups.filter { $0 == "\(stem) Tests.swift" || $0.hasPrefix("\(stem)+") && $0.hasSuffix(" Tests.swift") }.sorted()
            func shared(_ name: Swift.String) -> Swift.Int { zip(name, stem).prefix { $0 == $1 }.count }
            let rest = groups.filter { !own.contains($0) }.sorted { (shared($1), $0) < (shared($0), $1) }
            return (own, rest)
        }

        func seconds() throws(Fleet::Fleet.Error) -> (tests: Swift.Duration, files: [Swift.String]) {
            let coverage = part == nil ? "\(build)/coverage" : "\(copy)/.build/coverage/coverage"
            var total = Swift.Duration.zero
            var files: Swift.Set<Swift.String> = []
            for name in ["own", "tests"] {
                let stream = Test::Test.Apple.Stream(try Fleet.Application.Test.Limits.records("\(coverage)/events-\(name).jsonl"), root: root)
                for (test, wall) in stream.ended {
                    total += wall
                    if let file = test.place?.source.split(separator: "/").last { files.insert(Swift.String(file)) }
                }
            }
            return (total, files.sorted())
        }

        func group(
            _ file: Swift.String,
            _ runners: [Runner],
            in copy: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (group: Group?, unsteady: [Test::Test.Apple.Stream.Function]) {
            let selected = Self.filter(file)
            let events = "\(copy)/events-\(file)"
            var unsteady: Swift.Set<Test::Test.Apple.Stream.Function> = []
            var steady = runners
            for round in 0..<Self.baselines {
                for index in steady.indices {
                    let failed = try await Self.failed(steady[index], root: root, events: "\(events)-\(index)-\(round)", selected: selected, seconds: Self.longest)
                    unsteady.formUnion(failed)
                    steady[index].skipped += failed.sorted { $0.id < $1.id }
                }
            }
            let start = Swift.ContinuousClock.now
            let whole = try await Self.run(nil, steady, seconds: Self.longest, clock: Self.longest, times: "\(events)-times", selected: selected)
            let found = unsteady.sorted { $0.id < $1.id }
            guard whole.verdict == .unnoticed else {
                Console.Output.error("rule codes break: the tests of \(file) fail or run too long with nothing broken; they are left out\n")
                return (nil, found)
            }
            let seconds = Swift.max(Fleet::Fleet.Limits.runaway, 5 * whole.processor.seconds)
            return ((file, steady, try Self.clock(after: start.duration(to: .now)), seconds), found)
        }

        func judged(
            _ breaks: [(number: Swift.Int, found: Test::Test.Mutation)],
            _ files: [Swift.String],
            _ runners: [Runner],
            in copy: Swift.String,
            wholly: Swift.Bool,
            keeping keep: ([(number: Swift.Int, verdict: Verdict)]) throws(Fleet::Fleet.Error) -> Void
        ) async throws(Fleet::Fleet.Error) -> (verdicts: [Swift.Int: Verdict], unsteady: [Test::Test.Apple.Stream.Function], processor: Fleet.Application.Break.Spent) {
            let kept = try await Fleet.Application.Break.Kept(copy)
            var groups: [Swift.String: Group?] = [:]
            var unsteady: Swift.Set<Test::Test.Apple.Stream.Function> = []
            var verdicts: [Swift.Int: Verdict] = [:]
            var processor = Fleet.Application.Break.Spent.zero

            func prepared(_ wanted: [Swift.String]) async throws(Fleet::Fleet.Error) {
                let missing = Swift.Set(wanted.filter { groups[$0] == nil }).sorted()
                let made: [Swift.Result<(group: Group?, unsteady: [Test::Test.Apple.Stream.Function]), Fleet::Fleet.Error>] = await Async.Fanout(jobs: 4)
                    .map(missing) { file in
                        do throws(Fleet::Fleet.Error) {
                            return .success(try await group(file, runners, in: copy))
                        } catch {
                            return .failure(error)
                        }
                    }
                for (file, result) in zip(missing, made) {
                    switch result {
                    case .success(let value):
                        groups[file] = .some(value.group)
                        unsteady.formUnion(value.unsteady)

                    case .failure(let error): throw error
                    }
                }
                if try await !kept.isWhole() { try await kept.restore() }
            }

            func tried(_ round: [(number: Swift.Int, files: [Swift.String])]) async throws(Fleet::Fleet.Error) {
                var start = round.startIndex
                while start < round.endIndex {
                    let chunk = Swift.Array(round[start..<Swift.min(start + 4, round.endIndex)])
                    start += chunk.count
                    let own = groups
                    let runs: [Swift.Result<Run, Fleet::Fleet.Error>] = await Async.Fanout(jobs: 4).map(chunk) { entry in
                        do throws(Fleet::Fleet.Error) {
                            var spent = Fleet.Application.Break.Spent.zero
                            for file in entry.files {
                                guard let group = own[file] ?? nil else { continue }
                                let run = try await Self.run(
                                    entry.number,
                                    group.runners,
                                    seconds: group.seconds,
                                    clock: group.clock,
                                    times: "\(copy)/times-\(entry.number)",
                                    selected: Self.filter(file)
                                )
                                spent += run.processor
                                if run.verdict != .unnoticed { return .success((run.verdict, spent)) }
                            }
                            return .success((.unnoticed, spent))
                        } catch {
                            return .failure(error)
                        }
                    }
                    var found: [(number: Swift.Int, verdict: Verdict)] = []
                    for (entry, result) in zip(chunk, runs) {
                        switch result {
                        case .success(let run):
                            found.append((entry.number, run.verdict))
                            processor += run.processor

                        case .failure(let error): throw error
                        }
                    }
                    if try await !kept.isWhole() { try await kept.restore() }
                    for (number, verdict) in found { verdicts[number] = verdict }
                    try keep(found)
                }
            }

            let ordered = breaks.map { entry in (number: entry.number, order: Self.ordered(files, for: entry.found.file.description)) }
            try await prepared(ordered.flatMap(\.order.own))
            try await tried(ordered.map { ($0.number, $0.order.own) })
            let survivors = ordered.filter { verdicts[$0.number] == .unnoticed }
            guard wholly, !survivors.isEmpty else { return (verdicts, unsteady.sorted { $0.id < $1.id }, processor) }
            Console.Output.error("rule codes break: \(survivors.count) changes passed the tests of their file; they are tried with the other test files\n")
            try await prepared(survivors.flatMap(\.order.rest))
            try await tried(survivors.map { ($0.number, $0.order.rest) })
            return (verdicts, unsteady.sorted { $0.id < $1.id }, processor)
        }
    }
#endif
