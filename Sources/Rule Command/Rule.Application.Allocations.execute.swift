#if Command
    import File_System
    import Process
    import Rule
    import Rule_Counted

    extension Rule.Application.Allocations {
        static func execute(_ countings: inout [Counting], scratch: Swift.String, limit: Swift.Int) async throws(Rule::Rule.Error) {
            #if os(Linux)
                guard countings.contains(where: { !$0.grown.isEmpty }),
                    try await Rule.Application.Sweep.Lint.run(["valgrind", "--version"]).code == 0
                else { return }
                let folder = try Rule.Application.Rename.resolved(scratch)
                for index in countings.indices where !countings[index].grown.isEmpty {
                    let runner = "\(folder)/.build/release/\(Rule::Rule.Counted.Scratch.test(countings[index].library.target))-test-runner"
                    guard File(try Rule.Application.Compose.path(runner)).stat.isFile else { continue }
                    let instructions = try await Self.instructions(of: runner, in: folder, limit: limit)
                    for (test, counts) in instructions { countings[index].grown[test]?.take(instructions: counts) }
                }
            #endif
        }

        private static func instructions(
            of runner: Swift.String,
            in folder: File.Path,
            limit: Swift.Int
        ) async throws(Rule::Rule.Error) -> [Swift.String: [Swift.Int: Swift.Int]] {
            let progress = "\(folder)/progress"
            let output = "\(progress)/callgrind"
            let tests = try Rule.Application.Compose.path("\(progress)/tests")
            var instructions: [Swift.String: [Swift.Int: Swift.Int]] = [:]
            var begun: Swift.Set<Swift.String> = []
            while true {
                try Self.create(progress)
                Rule.Application.Sweep.remove(output)
                try Rule.Application.Rename.write("", to: tests)
                let run = try await Rule.Application.Compose().run(
                    [
                        "\(Rule::Rule.Counted.Suite.progress)=\(progress)/tests", "\(Rule::Rule.Counted.Suite.executing)=1",
                        "SWIFT_BACKTRACE=enable=no", "SWT_SWIFT_ERROR_BACKTRACING_ENABLED=0", "SWIFT_DETERMINISTIC_HASHING=1",
                    ] + Rule::Rule.Counted.Callgrind.command(output: output)
                        + [runner, "--testing-library", "swift-testing", "--no-parallel", "--filter", Rule::Rule.Counted.Suite.Marker.growing]
                        + begun.sorted().flatMap { ["--skip", Halted(test: $0, name: $0, why: "").pattern] },
                    shown: "valgrind --tool=callgrind \(Self.basename(runner))",
                    in: File.Directory(folder),
                    log: "\(folder)/callgrind.log",
                    silence: .seconds(Self.quiet(limit)),
                    watching: progress
                )
                let dumps = try Rule.Application.Compose.path(output)
                if File(dumps).stat.isFile {
                    let counted = Rule::Rule.Counted.Callgrind.instructions(try Rule.Application.Rename.text(at: dumps))
                    instructions.merge(counted) { $1 }
                }
                let more = try Rule.Application.Rename.text(at: tests).split(separator: "\n").map { Rule::Rule.Counted.Outcome.named(Swift.String($0)) }
                guard run.status != .exited(code: 0), !begun.isSuperset(of: more) else { return instructions }
                begun.formUnion(more)
            }
        }
    }
#endif
