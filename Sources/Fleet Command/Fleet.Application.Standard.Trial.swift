#if Command
    internal import Cardinal
    import Test
    import Test_Apple_Stream
    import Test_Coverage
    internal import Source
    internal import Source_Swift
    import File_System
    import JSON
    import Fleet
    import Fleet_Counted
    import Fleet_Limits
    import Fleet_Standard

    extension Fleet.Application.Standard {
        struct Trial {
            let limits: Fleet.Application.Test.Limits
            let runners: [Runner]
            let tagged: [Fleet::Fleet.Standard.Tagged]
            let libraries: [Test::Test.Coverage.Export.Library]
            let declared: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Application.Standard.Trial {
        typealias Runner = (path: Swift.String, tests: [Swift.String])
        typealias Run = (passed: [Swift.String], functions: [Test::Test.Coverage.Function])

        static let script = """
            set -e
            events=$1; sources=$2; runner=$3; shift 3
            rm -f "$events"*
            LLVM_PROFILE_FILE="$events-%p.profraw" "$runner" --testing-library swift-testing \
              --event-stream-output-path "$events" --event-stream-version \(Fleet.Application.Test.stream) "$@" > /dev/null 2>&1 || true
            tools=$(swift -print-target-info | sed -n 's/.*"runtimeResourcePath" *: *"\\(.*\\)".*/\\1/p')/../../bin
            "$tools/llvm-profdata" merge -sparse "$events"-*.profraw -o "$events.profdata"
            "$tools/llvm-cov" export -instr-profile="$events.profdata" "${runner%-test-runner}.so" "$sources"
            """

        static let stream = "6.4"

        static func tagged(_ records: [JSON]) -> [Fleet::Fleet.Standard.Tagged] {
            records.compactMap { record in
                let payload = record["payload"]
                guard Swift.String(record["kind"] as JSON?) == "test", Swift.String(payload["kind"] as JSON?) == "function",
                    let id = Swift.String(payload["id"] as JSON?), let tags = payload["tags"].array
                else { return nil }
                return (Swift.String(id.prefix(upTo: id.lastIndex(of: "/") ?? id.endIndex)), tags.compactMap { Swift.String($0 as JSON?) })
            }
        }

        static func built(in build: Swift.String) async throws(Fleet::Fleet.Error) -> Self {
            let limits = try Fleet.Application.Test.Limits.here(json: false)
            let root = limits.root
            let manifest = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/Package.swift"))
            let scratch = build.hasPrefix("/") ? build : "\(root)/\(build)"
            let nested = File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/Tests/Package.swift"))
            var runners: [Runner] = []
            var tagged: [Fleet::Fleet.Standard.Tagged] = []
            let events = "\(root)/.build/standard/tags"
            try Fleet.Application.Compose.make("\(root)/.build/standard")
            for suite in Fleet.Application.Coverage.suites(manifest: manifest, nested: nested, build: scratch) {
                let place = suite.package == "." ? scratch : "\(scratch)/tests"
                try Fleet.Application.Test.Limits.clear(built: place, .debug)
                let built = try await Fleet.Application.Sweep.Lint.run(
                    ["env", "-C", root, "swift", "build"] + suite.arguments + ["--build-tests"] + Fleet.Application.Coverage.counting + ["--enable-all-traits"]
                )
                guard built.code == 0 else { throw .unmeasured("the tests do not build:\n\(built.out.suffix(4000))\(built.err.suffix(4000))") }
                let own = suite.package == "." ? manifest : try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/\(suite.package)/Package.swift"))
                let targets = Fleet::Fleet.Counted.Manifest(own).tests
                for runner in try Fleet.Application.Test.Limits.runners(built: place, .debug) where targets.isEmpty || targets.contains(runner.target) {
                    Fleet.Application.Sweep.remove(events)
                    let listed = try await Fleet.Application.Sweep.Lint.run(
                        ["env", "LLVM_PROFILE_FILE=/dev/null", runner.path, "--testing-library", "swift-testing", "--list-tests"]
                            + ["--event-stream-output-path", events, "--event-stream-version", Self.stream]
                    )
                    tagged += Self.tagged(try Fleet.Application.Test.Limits.records(events))
                    runners.append((runner.path, listed.out.split(separator: "\n").map(Swift.String.init)))
                }
            }
            guard !runners.isEmpty else { throw .unmeasured("the build wrote no test runner; the tests of a clause are run on Linux") }
            let package = Fleet::Fleet.Counted.Manifest(manifest)
            var declared: Swift.Set<Swift.String> = []
            for library in package.libraries {
                for file in try Fleet.Application.Allocations.swiftFiles(under: "\(root)/\(library.path)") {
                    let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                    for declaration in Source::Source.Swift.declarations(in: text, traits: Swift.Set(package.traits)) {
                        declared.insert(Fleet::Fleet.Standard.Evidence.plain(declaration.spelled))
                    }
                }
            }
            return .init(
                limits: limits,
                runners: runners,
                tagged: tagged,
                libraries: package.libraries.map { ($0.target, "\(root)/\($0.path)") },
                declared: declared
            )
        }

        func evidence(for standard: Fleet::Fleet.Standard) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Standard.Evidence {
            var passed: Swift.Set<Swift.String> = []
            var runs: [Fleet::Fleet.Standard.Shown: [Test::Test.Coverage.Function]] = [:]
            for entry in standard.shown {
                let run = try await run(Swift.Set(entry.tests))
                passed.formUnion(run.passed)
                runs[entry] = run.functions
            }
            let mangled = Swift.Set(runs.values.joined().map(\.mangled)).sorted()
            let names = try await Fleet.Application.Coverage.demangle(mangled)
            guard names.isEmpty == mangled.isEmpty else { throw .unmeasured("swift demangle named none of the functions the tests ran") }
            var closed: Swift.Set<Swift.String> = []
            for issue in Swift.Set(standard.omissions.compactMap(\.issue)) {
                for named in Fleet.Application.Issue.named(in: issue) {
                    switch await Fleet.Application.Issue.state(of: named) {
                    case .open: break
                    case .closed: closed.insert(issue)
                    case .unread: throw .unmeasured("cannot read whether \(issue) is open")
                    }
                }
            }
            return .init(
                declared: declared,
                passed: passed,
                executed: runs.mapValues { functions in
                    Dictionary(
                        functions.map { (Fleet::Fleet.Standard.Evidence.function(names[$0.mangled] ?? $0.mangled), Swift.Int(clamping: $0.count)) },
                        uniquingKeysWith: Swift.max
                    )
                },
                closed: closed
            )
        }

        private func run(_ tests: Swift.Set<Swift.String>) async throws(Fleet::Fleet.Error) -> Run {
            var run: Run = ([], [])
            let scratch = "\(limits.root)/.build/standard"
            try Fleet.Application.Compose.make(scratch)
            for runner in runners {
                let own = runner.tests.filter(tests.contains)
                guard !own.isEmpty else { continue }
                let filters = own.flatMap { ["--filter", Test::Test.Apple.Stream.Function(id: $0, name: $0, place: nil).filter.dropLast() + "/"] }
                let ended = try await Fleet.Application.Sweep.Lint.run(
                    ["env", "-C", limits.root, "bash", "-c", Self.script, "bash", "\(scratch)/events", "\(limits.root)/Sources", runner.path] + filters
                )
                guard ended.code == 0 else { throw .unmeasured("the tests gave no coverage record: \(ended.err.suffix(2000))") }
                let stream = Test::Test.Apple.Stream(try Fleet.Application.Test.Limits.records("\(scratch)/events"), root: limits.root)
                let passed = Swift.Set(
                    stream.ended.map(\.test).filter { !stream.failed.contains($0) }.map { $0.id.prefix(upTo: $0.id.lastIndex(of: "/") ?? $0.id.endIndex) }
                )
                run.passed += own.filter { passed.contains(Swift.Substring($0)) }
                let export: JSON
                do throws(JSON.Error) {
                    export = try JSON.parse(ended.out)
                } catch {
                    throw .unmeasured("the coverage record of the tests is no JSON: \(error)")
                }
                run.functions += Test::Test.Coverage.Export(export).functions(root: limits.root, libraries: libraries)
            }
            return run
        }
    }
#endif
