#if Command
    import Async_Fanout
    import Console
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Break.Trial {
        static let rounds = 0..<24

        static let longest = 600

        static let shares = 5

        static let share = """
            shares=$1; shift
            if [ "$shares" != 0 ]; then ulimit -d "$(($(awk '/^MemTotal:/ { print $2 }' /proc/meminfo) / shares))" || exit 1; fi
            exec "$@"
            """

        static func measured(
            _ runner: Runner,
            in copy: Swift.String,
            _ configuration: Fleet.Application.Test.Limits.Configuration,
            longest: Swift.Int = Self.longest
        ) async throws(Fleet::Fleet.Error) -> Runner {
            var measured = runner
            measured.capped = true
            var run = try await run(nil, [measured], seconds: longest, clock: longest, times: "\(copy)/times")
            if run.verdict == .noticed {
                let uncapped = try await Self.run(nil, [runner], seconds: longest, clock: longest, times: "\(copy)/times")
                if uncapped.verdict != .noticed { (measured.capped, run) = (false, uncapped) }
            }
            guard run.verdict != .stopped else {
                throw .unmeasured(
                    "no break can be tried: with nothing broken, the tests of \(runner.path) take more than \(longest) seconds "
                        + "in the \(configuration.rawValue) copy, where they run one after another"
                )
            }
            measured.seconds = Swift.max(runner.seconds, 3 * run.processor.seconds)
            return measured
        }

        static func clock(beside seconds: Swift.Int) -> Swift.Int { longest &+ seconds }

        static func clock(after elapsed: Swift.Duration) throws(Fleet::Fleet.Error) -> Swift.Int {
            guard let spent = Fleet.Application.Break.Spent(elapsed) else {
                throw .unmeasured("the tests with nothing broken took \(elapsed), too long to try a break")
            }
            return 20 + 3 * spent.seconds
        }

        static func notice(_ runner: Runner, _ configuration: Fleet.Application.Test.Limits.Configuration) -> Swift.String? {
            guard runner.seconds > Fleet::Fleet.Limits.runaway else { return nil }
            return "rule codes break: one run of \(Fleet.Application.Allocations.basename(runner.path)) takes about \(runner.seconds / 3) seconds in the \(configuration.rawValue) copy; "
                + "\(rounds.count) runs with nothing broken and one for each change follow, four at a time"
        }

        func limited(
            _ runners: [Runner],
            in copy: Swift.String,
            _ configuration: Fleet.Application.Test.Limits.Configuration
        ) async throws(Fleet::Fleet.Error) -> [Runner] {
            var limited: [Runner] = []
            for runner in runners { limited.append(try await Self.measured(runner, in: copy, configuration)) }
            return limited
        }

        func steady(
            _ runners: [Runner],
            in copy: Swift.String,
            _ configuration: Fleet.Application.Test.Limits.Configuration
        ) async throws(Fleet::Fleet.Error) -> [Runner] {
            var steady: [Runner] = []
            for runner in runners {
                var measured = runner
                if let notice = Self.notice(measured, configuration) { Console.Output.error("\(notice)\n") }
                let root = root
                let runs: [Swift.Result<Swift.Set<Fleet::Fleet.Limits.Test>, Fleet::Fleet.Error>] = await Async.Fanout(jobs: 4)
                    .map(Swift.Array(Self.rounds)) { round in
                        do throws(Fleet::Fleet.Error) {
                            return .success(try await Self.failed(runner, root: root, events: "\(copy)/events-\(round)"))
                        } catch {
                            return .failure(error)
                        }
                    }
                var failures: [Fleet::Fleet.Limits.Test] = []
                for run in runs {
                    switch run {
                    case .success(let failed): failures += failed
                    case .failure(let error): throw error
                    }
                }
                let counts = Swift.Dictionary(grouping: failures) { $0 }.mapValues(\.count)
                if let broken = counts.first(where: { $0.value == Self.rounds.count })?.key {
                    throw .unmeasured("the test \(broken.name) fails in the \(configuration.rawValue) copy with every break switched off")
                }
                measured.skipped = counts.keys.sorted { $0.id < $1.id }
                steady.append(measured)
            }
            return steady
        }

        private static func failed(
            _ runner: Runner,
            root: Swift.String,
            events: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Swift.Set<Fleet::Fleet.Limits.Test> {
            defer { Fleet.Application.Sweep.remove(events) }
            let run = try await run(nil, [runner], seconds: runner.seconds, clock: clock(beside: runner.seconds), times: "\(events)-times", events: events)
            guard run.verdict != .unnoticed else { return [] }
            let failed = Fleet::Fleet.Limits.Stream(try Fleet.Application.Test.Limits.records(events), root: root).failed
            guard !failed.isEmpty else { throw .unmeasured("\(runner.path) fails with every break switched off, and names no test") }
            return failed
        }
    }
#endif
