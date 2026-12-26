#if Command
    import File_System
    import JSON
    import Rule
    import Rule_Counted
    import Rule_Coverage
    import Rule_Limits
    import Rule_Standard

    extension Rule.Application.Standard {
        struct Trial {
            let limits: Rule.Application.Test.Limits
            let runners: [Runner]
            let libraries: [Rule::Rule.Coverage.Export.Library]
            let declared: Swift.Set<Swift.String>
        }
    }

    extension Rule.Application.Standard.Trial {
        typealias Runner = (path: Swift.String, tests: [Swift.String])
        typealias Run = (passed: [Swift.String], functions: [Rule::Rule.Coverage.Function])

        static let script = """
            set -e
            events=$1; sources=$2; runner=$3; shift 3
            rm -f "$events"*
            LLVM_PROFILE_FILE="$events-%p.profraw" "$runner" --testing-library swift-testing \
              --event-stream-output-path "$events" --event-stream-version 0 "$@" > /dev/null 2>&1 || true
            tools=$(swift -print-target-info | sed -n 's/.*"runtimeResourcePath" *: *"\\(.*\\)".*/\\1/p')/../../bin
            "$tools/llvm-profdata" merge -sparse "$events"-*.profraw -o "$events.profdata"
            "$tools/llvm-cov" export -instr-profile="$events.profdata" "${runner%-test-runner}.so" "$sources"
            """

        static func built() async throws(Rule::Rule.Error) -> Self {
            let limits = try Rule.Application.Test.Limits.here(json: false)
            let root = limits.root
            let manifest = try Rule.Application.Rename.text(at: Rule.Application.Compose.path("\(root)/Package.swift"))
            let nested = File.System.Stat.exists(at: try Rule.Application.Compose.path("\(root)/Tests/Package.swift"))
            var runners: [Runner] = []
            for suite in Rule.Application.Coverage.suites(manifest: manifest, nested: nested, build: ".build") {
                let directory = "\(root)/\(suite.package)"
                let build = try await Rule.Application.Sweep.Lint.run(
                    ["env", "-C", directory, "swift", "build", "--build-tests", "--enable-code-coverage", "--enable-all-traits"]
                )
                guard build.code == 0 else { throw .unmeasured("the tests do not build:\n\(build.out.suffix(4000))\(build.err.suffix(4000))") }
                for runner in try limits.runners(in: suite.package, .debug) {
                    let listed = try await Rule.Application.Sweep.Lint.run(
                        ["env", "LLVM_PROFILE_FILE=/dev/null", runner.path, "--testing-library", "swift-testing", "--list-tests"]
                    )
                    runners.append((runner.path, listed.out.split(separator: "\n").map(Swift.String.init)))
                }
            }
            guard !runners.isEmpty else { throw .unmeasured("the build wrote no test runner; the tests of a clause are run on Linux") }
            let package = Rule::Rule.Counted.Manifest(manifest)
            var declared: Swift.Set<Swift.String> = []
            for library in package.libraries {
                for file in try Rule.Application.Allocations.swiftFiles(under: "\(root)/\(library.path)") {
                    let text = try Rule.Application.Rename.text(at: Rule.Application.Compose.path(file))
                    for declaration in Rule::Rule.Counted.declarations(in: text, traits: Swift.Set(package.traits)) {
                        declared.insert(Rule::Rule.Standard.Evidence.plain(declaration.spelled))
                    }
                }
            }
            return .init(
                limits: limits,
                runners: runners,
                libraries: package.libraries.map { ($0.target, "\(root)/\($0.path)") },
                declared: declared
            )
        }

        func evidence(for standard: Rule::Rule.Standard) async throws(Rule::Rule.Error) -> Rule::Rule.Standard.Evidence {
            let asked = Rule::Rule.Standard.Evidence(declared: declared, tests: runners.flatMap(\.tests))
            var passed: Swift.Set<Swift.String> = []
            var runs: [Rule::Rule.Standard.Shown: [Rule::Rule.Coverage.Function]] = [:]
            for entry in standard.shown {
                let run = try await run(Swift.Set(entry.tests.flatMap(asked.named)))
                passed.formUnion(run.passed)
                runs[entry] = run.functions
            }
            let mangled = Swift.Set(runs.values.joined().map(\.mangled)).sorted()
            let names = try await Rule.Application.Coverage.demangle(mangled)
            var closed: Swift.Set<Swift.String> = []
            for issue in Swift.Set(standard.omissions.compactMap(\.issue)) {
                for named in Rule.Application.Lint.Growth.Issue.named(in: issue)
                where await Rule.Application.Lint.Growth.Issue.state(of: named) == .closed { closed.insert(issue) }
            }
            return .init(
                declared: declared,
                tests: asked.tests,
                passed: passed,
                executed: runs.mapValues { functions in
                    Dictionary(
                        functions.map { (Rule::Rule.Standard.Evidence.function(names[$0.mangled] ?? $0.mangled), $0.count) },
                        uniquingKeysWith: Swift.max
                    )
                },
                closed: closed
            )
        }

        private func run(_ tests: Swift.Set<Swift.String>) async throws(Rule::Rule.Error) -> Run {
            var run: Run = ([], [])
            let scratch = "\(limits.root)/.build/standard"
            try Rule.Application.Compose.make(scratch)
            for runner in runners {
                let own = runner.tests.filter(tests.contains)
                guard !own.isEmpty else { continue }
                let filters = own.flatMap { ["--filter", Rule::Rule.Limits.Test(id: $0, name: $0, place: nil).filter.dropLast() + "/"] }
                let ended = try await Rule.Application.Sweep.Lint.run(
                    ["env", "-C", limits.root, "bash", "-c", Self.script, "bash", "\(scratch)/events", "\(limits.root)/Sources", runner.path] + filters
                )
                guard ended.code == 0 else { throw .unmeasured("the tests gave no coverage record: \(ended.err.suffix(2000))") }
                let stream = Rule::Rule.Limits.Stream(try Rule.Application.Test.Limits.records("\(scratch)/events"), root: limits.root)
                let passed = Swift.Set(
                    stream.ended.map(\.test).filter { !stream.failed.contains($0) }.map { $0.id.prefix(upTo: $0.id.lastIndex(of: "/") ?? $0.id.endIndex) }
                )
                run.passed += own.filter { passed.contains($0[...]) }
                let export: JSON
                do throws(JSON.Error) {
                    export = try JSON.parse(ended.out)
                } catch {
                    throw .unmeasured("the coverage record of the tests is no JSON: \(error)")
                }
                run.functions += Rule::Rule.Coverage.Export(export).functions(root: limits.root, libraries: libraries)
            }
            return run
        }
    }
#endif
