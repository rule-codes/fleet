#if Command
    package import Command
    import Console
    import JSON
    import Process
    import Process_Current
    package import Fleet

    extension Fleet.Application {
        package struct Benchmark: Swift.Sendable, Command::Command.`Protocol` {
            package var against: Swift.String = ""
            package var filter: Swift.String = "[Bb]enchmark"
            package var build: Swift.String = ".build"
            package var json: Swift.Bool = false

            package init() {}
        }
    }

    extension Fleet.Application.Benchmark {
        static let runs: Swift.UInt64 = 5

        package static var configuration: Command::Command.Configuration {
            .init(
                name: "benchmark",
                abstract: "Say whether HEAD made the package slower than another commit, by the package's own benchmarks.",
                discussion: """
                    Run it in a package directory whose HEAD is the commit to judge. It writes HEAD and the commit of \
                    --against out into two folders under <build>/benchmark, with the same versions of the dependencies, and \
                    builds the tests of both in release with every trait. Then it runs the benchmark tests of both in turn, \
                    \(runs) times each. What is not committed is not measured. A benchmark is a test that calls Benchmark.run \
                    and prints its result as "benchmark <name>: <number> ns per operation"; the tests are those whose name \
                    matches --filter. For each benchmark it prints the verdict, the name, the median of each side with the \
                    least and the most, and the change of the median. Slower means that the median is more than 5% higher and \
                    the two sets of runs do not overlap; faster is the reverse; noisy means that the medians differ by more \
                    than 5% and the runs overlap; same is the rest. When a benchmark is slower, both sides run \(runs) times \
                    more, and it stays slower only when the second set says so too: with many benchmarks, one set of \
                    \(runs) parts by chance now and then. A benchmark that only one side has is named and not judged. --json \
                    prints one JSON object per benchmark and last one with the state. The exit status is 0 when nothing is \
                    slower, 1 when a benchmark is slower, and 2 when it could not run or no benchmark could be judged.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.against, name: .long(.literal("against")), placeholder: "commit", help: .init(abstract: "The commit to compare HEAD with."))
                Command::Command.Option(
                    \.filter,
                    name: .long(.literal("filter")),
                    placeholder: "regex",
                    help: .init(abstract: "The tests to run, as swift test --filter takes them (default: [Bb]enchmark).")
                )
                Command::Command.Option(\.build, name: .long(.literal("build")), placeholder: "directory", help: .init(abstract: "The build directory (default: .build)."))
                Command::Command.Flag(\.json, name: .long(.literal("json")), help: .init(abstract: "Print one JSON object per benchmark, and for the package."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try await judged()
            } catch {
                Console.Output.error("rule codes benchmark: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func judged() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            guard !against.isEmpty else { throw .configuration("--against names no commit") }
            let commits = (before: try await Self.commit(against), after: try await Self.commit("HEAD"))
            let root = try Fleet.Application.Conformances.absolute(".")
            let name = Fleet.Application.Allocations.basename(root)
            try Fleet.Application.Allocations.create("\(build)/benchmark")
            let scratch = try Fleet.Application.Conformances.absolute("\(build)/benchmark")
            let before = Side(root: "\(scratch)/before/\(name)", filter: filter)
            let after = Side(root: "\(scratch)/after/\(name)", filter: filter)
            try await before.extract(commits.before)
            try await after.extract(commits.after)
            try await before.build()
            let resolved = Fleet.Application.Sweep.Pinned.resolved
            try Fleet.Application.Allocations.mirror(from: "\(before.root)/\(resolved)", to: "\(after.root)/\(resolved)")
            try await after.build()

            var rounds = [try await Self.round(before, after)]
            var results = Result.judged(rounds)
            if results.contains(where: { $0.verdict == .slower }) {
                rounds.append(try await Self.round(before, after))
                results = Result.judged(rounds)
            }
            return report(results, commits: commits)
        }

        private static func round(_ before: Side, _ after: Side) async throws(Fleet::Fleet.Error) -> Result.Round {
            var round: Result.Round = ([], [])
            for index in 0..<runs {
                if index.isMultiple(of: 2) {
                    round.before.append(try await before.run())
                    round.after.append(try await after.run())
                } else {
                    round.after.append(try await after.run())
                    round.before.append(try await before.run())
                }
            }
            return round
        }

        private static func commit(_ name: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            let read = try await Fleet.Application.Sweep.Lint.run(["git", "rev-parse", "--verify", "--quiet", "--end-of-options", "\(name)^{commit}"])
            guard read.code == 0 else { throw .configuration("\(name) names no commit here") }
            return Swift.String(read.out.prefix { !$0.isWhitespace })
        }

        private func report(_ results: [Result], commits: (before: Swift.String, after: Swift.String)) -> Swift.Int32 {
            let state = Self.state(of: results)
            for result in results { print(json ? result.json.serialize() : result.line) }
            func count(_ verdict: Verdict) -> Swift.Int { results.count { $0.verdict == verdict } }
            if json {
                let counts = [Verdict.slower, .faster, .same, .noisy, .missing].map { ($0.spelled, JSON.number(count($0))) }
                print(JSON.object([("state", .string(state.name)), ("before", .string(commits.before)), ("after", .string(commits.after))] + counts).serialize())
            } else if results.isEmpty {
                print("empty: no test that matches \(filter) prints a line \"benchmark <name>: <number> ns per operation\"")
            } else {
                let judged = results.count { $0.verdict != .missing }
                print(
                    "\(state.name): \(commits.after.prefix(12)) against \(commits.before.prefix(12)): \(judged) benchmarks judged, \(count(.slower)) slower, "
                        + "\(count(.faster)) faster, \(count(.same)) same, \(count(.noisy)) noisy; \(count(.missing)) only on one side"
                )
            }
            return state.code
        }

        static func state(of results: [Result]) -> (name: Swift.String, code: Swift.Int32) {
            if results.contains(where: { $0.verdict == .slower }) { return ("red", 1) }
            return results.contains { $0.verdict != .missing } ? ("green", 0) : ("empty", 2)
        }
    }
#endif
