#if Command
    import File_System
    import Process
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite

    extension Fleet.Application.Allocations {
        static func execute(_ countings: inout [Counting], scratch: Swift.String, limit: Limit) async throws(Fleet::Fleet.Error) {
            #if os(Linux)
                guard countings.contains(where: { !$0.grown.isEmpty }),
                    try await Fleet.Application.Sweep.Lint.run(["valgrind", "--version"]).code == 0
                else { return }
                let folder = try Fleet.Application.Rename.resolved(scratch)
                for index in countings.indices where !countings[index].grown.isEmpty {
                    guard let runner = try Self.runner(of: countings[index], in: scratch) else { continue }
                    let instructions = try await Self.instructions(of: runner, besides: countings[index].skipped, in: folder, limit: limit)
                    for (test, counts) in instructions { countings[index].grown[test]?.take(instructions: counts) }
                }
            #endif
        }

        static func runner(of counting: Counting, in scratch: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String? {
            #if os(Linux)
                let folder = try Fleet.Application.Rename.resolved(scratch)
                let runner = "\(folder)/.build/release/\(Benchmark.Suite.Package.test(counting.library.target))-test-runner"
                return File(try Fleet.Application.Compose.path(runner)).stat.isFile ? runner : nil
            #else
                return nil
            #endif
        }

        private static func instructions(
            of runner: Swift.String,
            besides skipped: Swift.Set<Swift.String>,
            in folder: File.Path,
            limit: Limit
        ) async throws(Fleet::Fleet.Error) -> [Swift.String: [Swift.Int: Swift.Int]] {
            let progress = "\(folder)/progress"
            let output = "\(progress)/callgrind"
            let tests = try Fleet.Application.Compose.path("\(progress)/tests")
            var instructions: [Swift.String: [Swift.Int: Swift.Int]] = [:]
            var begun: Swift.Set<Swift.String> = []
            while true {
                Fleet.Application.Sweep.remove(output)
                try Fleet.Application.Rename.write("", to: tests)
                let run = try await Fleet.Application.Compose().run(
                    [
                        "\(Benchmark.Suite.progress)=\(progress)/tests", "\(Benchmark.Suite.executing)=1",
                        "SWIFT_BACKTRACE=enable=no", "SWT_SWIFT_ERROR_BACKTRACING_ENABLED=0", "SWIFT_DETERMINISTIC_HASHING=1",
                    ] + Benchmark.Callgrind.command(output: output)
                        + [runner, "--testing-library", "swift-testing", "--no-parallel", "--filter", Benchmark.Suite.Marker.growing]
                        + begun.union(skipped).sorted().flatMap { ["--skip", Halted(test: $0, name: $0, why: "").pattern] },
                    shown: "valgrind --tool=callgrind \(Self.basename(runner))",
                    in: File.Directory(folder),
                    log: "\(folder)/callgrind.log",
                    silence: .seconds(limit.quiet),
                    watching: progress
                )
                let dumps = try Fleet.Application.Compose.path(output)
                if File(dumps).stat.isFile {
                    let counted = Benchmark.Callgrind.instructions(try Fleet.Application.Rename.text(at: dumps))
                    instructions.merge(counted) { $1 }
                }
                let more = try Fleet.Application.Rename.text(at: tests).split(separator: "\n").map { Benchmark.Suite.Outcome.named(Swift.String($0)) }
                guard run.status != .exited(code: 0), !begun.isSuperset(of: more) else { return instructions }
                begun.formUnion(more)
            }
        }
    }
#endif
