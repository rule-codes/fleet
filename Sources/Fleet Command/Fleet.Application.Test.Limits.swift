#if Command
    import Test
    import Test_Apple_Stream
    import Kernel
    import Console
    import DWARF
    import File_System
    import JSON
    import Object_Code
    import Process
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Test {
        struct Limits {
            let root: Swift.String
            let json: Swift.Bool
            let runaway: Swift.Int
        }
    }

    extension Fleet.Application.Test.Limits {
        typealias Runner = (target: Swift.String, path: Swift.String)

        static func here(json: Swift.Bool) throws(Fleet::Fleet.Error) -> Self {
            .init(root: try Fleet.Application.Test.Required.here(json: json).root, json: json, runaway: Fleet::Fleet.Limits.runaway)
        }

        static let build = Configuration.release.build

        static func script(shown: Swift.Bool) -> Swift.String {
            """
            times=$1; seconds=$2; shift 2
            ulimit -S -t "$seconds" && ulimit -H -t "$((seconds + 5))"
            LC_NUMERIC=C TIMEFORMAT='\(Fleet::Fleet.Limits.Cost.format)'
            { time "$@" \(shown ? ">&3 2>&3" : "> /dev/null 2>&1"); } 3>&2 2>"$times"
            """
        }

        func measured(package: Swift.String, directories: [Swift.String]) async throws(Fleet::Fleet.Error) -> (findings: [Fleet::Fleet.Limits.Finding], code: Swift.Int32) {
            var findings: [Fleet::Fleet.Limits.Finding] = []
            var total = Fleet.Application.Break.Spent.zero
            var tests: [Test::Test.Apple.Stream.Function] = []
            var code: Swift.Int32 = 0
            for directory in directories {
                let runners = try runners(in: directory)
                guard !runners.isEmpty else { throw .unmeasured("the build of \(directory) wrote no test runner; the limits are measured on Linux") }
                findings += try symbols(in: directory, targets: runners.map(\.target))
                for runner in runners {
                    let isLive = Fleet::Fleet.Limits.isLive(target: runner.target)
                    let full = try await run(runner, in: directory, filter: nil)
                    if code == 0 { code = Fleet::Fleet.Limits.status(full.code) }
                    if full.isRunaway { findings.append(.runaway(runner.target, running: full.stream.running, after: runaway)) }
                    guard !isLive else { continue }
                    let empty = try await run(runner, in: directory, filter: Fleet::Fleet.Limits.nothing)
                    total += full.processor.less(empty.processor)
                    tests += full.stream.ended.map(\.test)
                    for (test, wall) in full.stream.ended where wall >= Fleet::Fleet.Limits.test {
                        if let verdict = try await alone(test, runner, in: directory, empty: empty.processor) { findings.append(.init(test, verdict)) }
                    }
                }
            }
            if let finding = Fleet::Fleet.Limits.Finding.package(package, processor: total.duration) { findings.append(finding) }
            Console.Output.error("rule codes test --limits: \(tests.count) tests used \(total.spelled) of processor time\n")
            return (findings, code)
        }

        func alone(
            _ test: Test::Test.Apple.Stream.Function,
            _ runner: Runner,
            in directory: Swift.String,
            empty: Fleet.Application.Break.Spent
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Limits.Verdict? {
            var reruns: [Fleet::Fleet.Limits.Cost] = []
            while reruns.count < Fleet::Fleet.Limits.reruns {
                let rerun = try await run(runner, in: directory, filter: test.filter)
                guard let wall = rerun.stream.ended.first(where: { $0.test.id == test.id })?.wall else {
                    throw .unmeasured("the test \(test.id) did not run alone")
                }
                reruns.append(.init(wall: wall, processor: rerun.processor.less(empty).duration))
                guard Fleet::Fleet.Limits.Verdict(reruns) != nil else { return nil }
            }
            return .init(reruns)
        }

        func run(
            _ runner: Runner,
            in directory: Swift.String,
            filter: Swift.String?
        ) async throws(Fleet::Fleet.Error) -> (stream: Test::Test.Apple.Stream, processor: Fleet.Application.Break.Spent, code: Swift.Int32, isRunaway: Swift.Bool) {
            let scratch = "\(root)/.build/limits"
            try Fleet.Application.Compose.make(scratch)
            let (times, events) = ("\(scratch)/times", "\(scratch)/events.jsonl")
            Fleet.Application.Sweep.remove(events)
            var arguments = [runner.path, "--testing-library", "swift-testing", "--no-parallel"]
            arguments += Fleet.Application.Test.events(at: events)
            if let filter { arguments += ["--filter", filter] }
            let place = try Fleet.Application.Compose.path(directory == "." ? root : "\(root)/\(directory)")
            let command = ["bash", "-c", Self.script(shown: filter == nil), "bash", times, "\(runaway)"] + arguments
            let ended = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) -> Process.Output in
                do throws(Process.Error) {
                    return try Process.Spawn.run(.init(executable: "/usr/bin/env", arguments: command, directory: place))
                } catch {
                    throw .process("cannot run \(runner.path): \(error)")
                }
            }
            let code: Swift.Int32
            switch ended.status {
            case .exited(let value): code = value
            case .signaled(let signal), .stopped(let signal): code = Swift.Int32(truncatingIfNeeded: 128 + Swift.Int(signal))
            }
            let processor = try Fleet.Application.Break.Timed.processor(times: times, of: runner.path, ended: ended)
            let stopped = Self.isRunaway(code: code, processor: processor.duration, runaway: runaway)
            return (.init(try Self.records(events), root: root), processor, code, stopped)
        }

        static func isRunaway(code: Swift.Int32, processor: Swift.Duration, runaway: Swift.Int) -> Swift.Bool {
            #if os(Windows)
                return false
            #else
                switch Swift.Int(code) - 128 {
                case Swift.Int(Kernel.Signal.Number.cpuLimit.rawValue): return true
                case Swift.Int(Kernel.Signal.Number.kill.rawValue): return processor >= .seconds(runaway)
                default: return false
                }
            #endif
        }

        static func records(_ events: Swift.String) throws(Fleet::Fleet.Error) -> [JSON] {
            let path = try Fleet.Application.Compose.path(events)
            guard File.System.Stat.exists(at: path) else { return [] }
            return try Fleet.Application.Rename.text(at: path).split(separator: "\n").compactMap { line in
                do throws(JSON.Error) { return try JSON.parse(Swift.String(line)) } catch { return nil }
            }
        }

        func runners(in directory: Swift.String, _ configuration: Configuration = .release) throws(Fleet::Fleet.Error) -> [Runner] {
            try Self.runners(built: "\(root)/\(directory)/.build", configuration)
        }

        static func runners(built scratch: Swift.String, _ configuration: Configuration) throws(Fleet::Fleet.Error) -> [Runner] {
            let products = "\(scratch)/out/Products"
            guard File.System.Stat.exists(at: try Fleet.Application.Compose.path(products)) else { return [] }
            let suffix = "-test-runner"
            var runners: [Runner] = []
            for kind in try Fleet.Application.Sweep.Graph.entries(of: products).sorted() where kind.hasPrefix(configuration.folder) {
                for name in try Fleet.Application.Sweep.Graph.entries(of: "\(products)/\(kind)").sorted() where name.hasSuffix(suffix) {
                    runners.append((Swift.String(name.dropLast(suffix.count)), "\(products)/\(kind)/\(name)"))
                }
            }
            return runners
        }

        static func clear(built scratch: Swift.String, _ configuration: Configuration) throws(Fleet::Fleet.Error) {
            let products = "\(scratch)/out/Products"
            guard File.System.Stat.exists(at: try Fleet.Application.Compose.path(products)) else { return }
            let suffix = "-test-runner"
            for kind in try Fleet.Application.Sweep.Graph.entries(of: products) where kind.hasPrefix(configuration.folder) {
                for name in try Fleet.Application.Sweep.Graph.entries(of: "\(products)/\(kind)") {
                    if name.hasSuffix(suffix) {
                        Fleet.Application.Sweep.remove("\(products)/\(kind)/\(name.dropLast(suffix.count)).so")
                    } else if !name.hasSuffix(".xctest") {
                        continue
                    }
                    Fleet.Application.Sweep.remove("\(products)/\(kind)/\(name)")
                }
            }
        }
    }

    extension Fleet.Application.Test.Limits {
        func symbols(in directory: Swift.String, targets: [Swift.String]) throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Limits.Finding] {
            let judged = Swift.Set(targets.filter { !Fleet::Fleet.Limits.isLive(target: $0) })
            let objects = try Fleet.Application.Allocations.objects(under: "\(root)/\(directory)/.build/out/Intermediates.noindex")
                .filter { Self.target(of: $0.label).map(judged.contains) ?? false }
            let graph: `Object Code`.Graph
            do throws(`Object Code`.Error) {
                graph = try `Object Code`.Graph(reading: objects)
            } catch {
                throw .unmeasured("cannot read the compiled tests: \(error)")
            }
            var places: Swift.Set<Fleet::Fleet.Limits.Import> = []
            for (function, target) in graph.functions.compactMap({ function in Self.target(of: function.object).map { (function, $0) } }) {
                for call in function.calls {
                    guard case .external(let symbol) = call.target, let forbidden = Fleet::Fleet.Limits.Forbidden(symbol: symbol) else { continue }
                    places.insert(.init(forbidden, target: target, place: call.line.flatMap(place)))
                }
                for reference in function.references {
                    guard let forbidden = Fleet::Fleet.Limits.Forbidden(symbol: reference.symbol) else { continue }
                    places.insert(.init(forbidden, target: target, place: reference.line.flatMap(place)))
                }
            }
            return Fleet::Fleet.Limits.Import.findings(places)
        }

        static func target(of object: Swift.String) -> Swift.String? {
            object.split(separator: "/").last { $0.hasSuffix("-p.build") }.map { Swift.String($0.dropLast("-p.build".count)) }
        }

        func place(_ line: `Object Code`.Line) -> Test::Test.Apple.Stream.Place? {
            guard line.line > 0, line.file.text.hasPrefix(root + "/") else { return nil }
            return .init(source: Swift.String(line.file.text.dropFirst(root.count + 1)), line: Swift.Int(clamping: line.line))
        }

        func show(_ findings: [Fleet::Fleet.Limits.Finding]) {
            for finding in findings {
                guard json else {
                    print(finding)
                    continue
                }
                print(
                    JSON.object([
                        ("rule", .string(finding.code.description)), ("subject", .string(finding.subject)),
                        ("file", finding.place.map { .string($0.source) } ?? .null), ("line", finding.place.map { .number($0.line) } ?? .null),
                        ("advice", .string(finding.advice)),
                    ]).serialize()
                )
            }
        }
    }
#endif
