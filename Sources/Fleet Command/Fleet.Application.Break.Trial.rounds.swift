#if Command
    import Test
    import Test_Apple_Stream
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

        typealias Steady = (runners: [Runner], switched: [Test::Test.Apple.Stream.Function])

        func steady(
            _ runners: [Runner],
            in copy: Swift.String,
            _ configuration: Fleet.Application.Test.Limits.Configuration
        ) async throws(Fleet::Fleet.Error) -> Steady {
            var steady: Steady = ([], [])
            for runner in runners {
                var measured = runner
                if let notice = Self.notice(measured, configuration) { Console.Output.error("\(notice)\n") }
                let root = root
                let runs: [Swift.Result<Swift.Set<Test::Test.Apple.Stream.Function>, Fleet::Fleet.Error>] = await Async.Fanout(jobs: 4)
                    .map(Swift.Array(Self.rounds)) { round in
                        do throws(Fleet::Fleet.Error) {
                            return .success(try await Self.failed(runner, root: root, events: "\(copy)/events-\(round)"))
                        } catch {
                            return .failure(error)
                        }
                    }
                var failures: [Test::Test.Apple.Stream.Function] = []
                for run in runs {
                    switch run {
                    case .success(let failed): failures += failed
                    case .failure(let error): throw error
                    }
                }
                let counts = Swift.Dictionary(grouping: failures) { $0 }.mapValues(\.count)
                let always = Swift.Set(counts.filter { $0.value == Self.rounds.count }.keys)
                if !always.isEmpty {
                    let broken = try await failing(always, of: runner, configuration)
                    if let test = broken.min(by: { $0.id < $1.id }) {
                        throw .unmeasured("the test \(test.name) fails in the \(configuration.rawValue) copy with every break switched off, and in a build without the switches")
                    }
                    steady.switched += always.sorted { $0.id < $1.id }
                }
                measured.skipped = counts.keys.sorted { $0.id < $1.id }
                steady.runners.append(measured)
            }
            return steady
        }

        private func failing(
            _ tests: Swift.Set<Test::Test.Apple.Stream.Function>,
            of runner: Runner,
            _ configuration: Fleet.Application.Test.Limits.Configuration
        ) async throws(Fleet::Fleet.Error) -> Swift.Set<Test::Test.Apple.Stream.Function> {
            let plain = "\(copy).plain"
            try await prepare(plain, isSwitched: false)
            let compiled = try await compile(plain, configuration)
            guard compiled.code == 0 else { throw .unmeasured("the package without the breaks does not build in \(configuration.rawValue):\n\(Self.tail(compiled.output))") }
            let name = Fleet.Application.Allocations.basename(runner.path)
            guard var same = try runners(in: plain, configuration).first(where: { Fleet.Application.Allocations.basename($0.path) == name }) else {
                throw .unmeasured("the build without the breaks wrote no test runner \(name)")
            }
            (same.seconds, same.capped) = (runner.seconds, runner.capped)
            var failing = tests
            for round in 0..<3 where !failing.isEmpty {
                failing.formIntersection(try await Self.failed(same, root: root, events: "\(plain)/events-\(round)"))
            }
            return failing
        }

        static func failed(
            _ runner: Runner,
            root: Swift.String,
            events: Swift.String,
            selected: [Swift.String] = [],
            seconds: Swift.Int? = nil
        ) async throws(Fleet::Fleet.Error) -> Swift.Set<Test::Test.Apple.Stream.Function> {
            defer { Fleet.Application.Sweep.remove(events) }
            let limit = seconds ?? runner.seconds
            let run = try await run(nil, [runner], seconds: limit, clock: clock(beside: limit), times: "\(events)-times", events: events, selected: selected)
            guard run.verdict != .unnoticed else { return [] }
            let failed = Test::Test.Apple.Stream(try Fleet.Application.Test.Limits.records(events), root: root).failed
            guard !failed.isEmpty else { throw .unmeasured("\(runner.path) fails with every break switched off, and names no test") }
            return failed
        }
    }
#endif
