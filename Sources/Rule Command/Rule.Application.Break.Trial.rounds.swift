#if Command
    import Async_Fanout
    import Console
    import Rule
    import Rule_Limits

    extension Rule.Application.Break.Trial {
        static let rounds = 24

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
            _ configuration: Rule.Application.Test.Limits.Configuration,
            longest: Swift.Int = Self.longest
        ) async throws(Rule::Rule.Error) -> Runner {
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
            measured.seconds = Swift.max(runner.seconds, 3 * Swift.Int(run.processor.components.seconds + 1))
            return measured
        }

        static func notice(_ runner: Runner, _ configuration: Rule.Application.Test.Limits.Configuration) -> Swift.String? {
            guard runner.seconds > Rule::Rule.Limits.runaway else { return nil }
            return "rule codes break: one run of \(runner.path.split(separator: "/").last ?? "") takes about \(runner.seconds / 3) seconds in the \(configuration.rawValue) copy; "
                + "\(rounds) runs with nothing broken and one for each change follow, four at a time"
        }

        func steady(
            _ runners: [Runner],
            in copy: Swift.String,
            _ configuration: Rule.Application.Test.Limits.Configuration
        ) async throws(Rule::Rule.Error) -> [Runner] {
            var steady = runners
            for index in runners.indices {
                steady[index] = try await Self.measured(runners[index], in: copy, configuration)
                if let notice = Self.notice(steady[index], configuration) { Console.Output.error("\(notice)\n") }
                let runner = steady[index]
                let root = root
                let runs: [Swift.Result<Swift.Set<Rule::Rule.Limits.Test>, Rule::Rule.Error>] = await Async.Fanout(jobs: 4)
                    .map(Swift.Array(0..<Self.rounds)) { round in
                        do throws(Rule::Rule.Error) {
                            return .success(try await Self.failed(runner, root: root, events: "\(copy)/events-\(round)"))
                        } catch {
                            return .failure(error)
                        }
                    }
                var counts: [Rule::Rule.Limits.Test: Swift.Int] = [:]
                for run in runs { for test in try run.get() { counts[test, default: 0] += 1 } }
                if let broken = counts.first(where: { $0.value == Self.rounds })?.key {
                    throw .unmeasured("the test \(broken.name) fails in the \(configuration.rawValue) copy with every break switched off")
                }
                steady[index].skipped = counts.keys.sorted { $0.id < $1.id }
            }
            return steady
        }

        private static func failed(
            _ runner: Runner,
            root: Swift.String,
            events: Swift.String
        ) async throws(Rule::Rule.Error) -> Swift.Set<Rule::Rule.Limits.Test> {
            defer { Rule.Application.Sweep.remove(events) }
            let run = try await run(nil, [runner], seconds: runner.seconds, clock: longest + runner.seconds, times: "\(events)-times", events: events)
            guard run.verdict != .unnoticed else { return [] }
            let failed = Rule::Rule.Limits.Stream(try Rule.Application.Test.Limits.records(events), root: root).failed
            guard !failed.isEmpty else { throw .unmeasured("\(runner.path) fails with every break switched off, and names no test") }
            return failed
        }
    }
#endif
