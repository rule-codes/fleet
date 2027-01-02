#if Command
    internal import Cardinal
    internal import Text
    internal import Test
    internal import Test_Apple_Stream
    internal import Test_Coverage
    internal import Source
    internal import Source_Swift
    import ECMA_48
    package import Command
    import Console
    import File_System
    import Git
    import JSON
    import Path
    import Package_Manager_Model
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Fleet_Coverage
    import Fleet_Limits
    import Fleet_Readme
    import Fleet_Sweep

    extension Fleet.Application {
        package struct Coverage: Sendable, Command::Command.`Protocol` {
            package var build: Swift.String
            package var json: Swift.Bool

            package init(build: Swift.String = ".build", json: Swift.Bool = false) {
                self.build = build
                self.json = json
            }
        }
    }

    extension Fleet.Application.Coverage {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "coverage",
                abstract: "Say which functions of the package's library targets its tests executed.",
                discussion: """
                    Run it in a package directory. It runs `swift build --build-tests --enable-code-coverage` in a \
                    debug build and then `swift test --skip-build`, and again for the package of tests at \
                    Tests/Package.swift when it is there (a function ran when either ran it), and reads what llvm-cov \
                    exports of the sources of the package's own libraries; the dependencies \
                    are left out, since their export does not fit in the memory of a runner. Every trait of the \
                    package is enabled, so that code under a trait is measured. For each library target \
                    it prints every function with a coverage record, its file and line, and how often the tests ran \
                    it; a function with no record is not shown (a protocol requirement, a stored property, code the \
                    compiler did not emit). A function in a file under a folder named Generated is printed with --json \
                    and is in neither the verdict nor the totals. So is one in a file that is not Swift and that the manifest \
                    excludes from its target: such a file is compiled only where a source of the target includes it, as a \
                    shim does with C source of others that the package carries. What no test can run is an exception, printed with its \
                    reason and in neither the verdict nor the totals; so is the closure the compiler makes for the \
                    right-hand side of ||, && and ??, which is part of the function that holds it, and the closure it makes for ... \
                    in an unbounded slice (x[...]), whose parameter type has no values. The others are a function, property or closure that returns Never, \
                    a function or closure with a Never parameter, what is written inside either, and the message of \
                    precondition, preconditionFailure, fatalError, assert and assertionFailure. Their condition, and \
                    every other autoclosure, is judged. On Linux the tests are linked with a handler that writes the \
                    counters of a process that a trap ends, so what an exit test ran has run, the lines before the trap \
                    included, and so has what ran before a call of _exit; elsewhere those counters are lost. The counters are atomic, \
                    so tests that run at the same time lose no count. The body of a loop over a parameter pack has no count of \
                    its own from the compiler (rule-codes/toolchain-issues#175); its lines count as executed when the code around the loop ran. A public declaration under `#if os(...)` or `#if canImport(...)` whose \
                    condition does not hold where it runs does not exist there: it is printed as an exception, absent \
                    on this platform, and asked of the compiler with `swiftc -typecheck`. The state is green when every \
                    function with a record ran, red when one never ran, when a library target that declares functions \
                    has none measured (its code is under a condition the build did not enable), or when the tests gave \
                    no record while the libraries declare package functions, notbuilt when the tests gave no record \
                    because a package it depends on does not compile, and empty when they declare none. A library target is every target that is no test, no \
                    test support, no executable, no macro and no plugin, whether a product holds it or not; an executable and a macro are not measured, and named on standard error and in the totals of --json. --json prints instead one \
                    JSON object per function (target, function, file, line, count, state executed or never executed), \
                    one per exception (target, function, file, line, reason, state exception), one per declaration \
                    absent on this platform (target, declaration, state absent), and last the \
                    package's state with its totals. The exit status is 0 when green or empty, 1 when red or notbuilt, and 2 \
                    when it could not run.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.build,
                    name: .long(.literal("build")),
                    placeholder: "directory",
                    help: .init(abstract: "The build directory (default: .build).")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "Print one JSON object per function, per exception, per absent declaration, and for the package.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try await measured()
            } catch {
                Console.Output.error("rule codes coverage: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func measured() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let root = "\(try Fleet.Application.Rename.resolved("."))"
            let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("Package.swift"))
            let manifest = Fleet::Fleet.Counted.Manifest(text)
            guard let package = manifest.name else { throw .configuration("Package.swift names no package") }
            let code = try await Fleet.Application.Break.Graph.of(root).code
            let libraries = Self.libraries(of: manifest, code: code)
            let held = Swift.Set(libraries.map(\.target))
            let outside = code.map { "\($0.name)" }.filter { !held.contains($0) }
            for target in outside { Console.Output.error("\(Fleet::Fleet.Sweep.Reports.outside(target))\n") }
            let traits = Swift.Set(manifest.traits)
            var declarations: [Swift.String: [Source::Source.Swift.Declaration]] = [:]
            var unrecordable: [Swift.String: Test::Test.Coverage.Unrecordable] = [:]
            var uncounted: [Swift.String: Test::Test.Coverage.Uncounted] = [:]
            func vendored(_ file: Path::Path) -> Swift.Bool {
                Git::Git.Path(rawValue: file.string).map { path in libraries.contains { $0.excludes(path) } } ?? false
            }
            for library in libraries {
                for file in try Fleet.Application.Allocations.swiftFiles(under: library.path.description)
                where !file.split(separator: "/").dropLast().contains("Generated") {
                    let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                    declarations[library.target, default: []] += Source::Source.Swift.declarations(in: text, traits: traits)
                    unrecordable[file] = .init(source: text)
                    uncounted[file] = .init(source: text)
                }
            }
            let absent = try await Self.absent(declarations, scratch: "\(build)/coverage")
            var declared: [Swift.String: Swift.Int] = [:]
            for (target, found) in declarations {
                let gone = Swift.Set(absent[target] ?? [])
                declared[target] = found.count { $0.kind != .enumCase && !$0.stored && !gone.contains($0.spelled) }
            }
            let (exports, failed, output, _) = try await Self.exports(manifest: text, root: root, build: build, holding: libraries.map(\.path.description))
            var functions: [Test::Test.Coverage.Function]?
            var lines: [Swift.String: (count: Swift.Int, covered: Swift.Int)] = [:]
            if !exports.isEmpty {
                let export = Test::Test.Coverage.Export(exports)
                let directories = try libraries.map { library throws(Fleet::Fleet.Error) in
                    (target: library.target, directory: "\(root)/\(library.path)")
                }
                var read = export.functions(root: root, libraries: directories)
                let names = try await Self.demangle(read.map(\.mangled))
                let signatures = Test::Test.Coverage.Demangling.exceptions(try await Self.demangled(read.map(\.mangled), ["--expand"]))
                for index in read.indices {
                    let function = read[index]
                    read[index].name = names[function.mangled] ?? function.mangled
                    read[index].exception =
                        unrecordable[function.file.description]?.exception(of: read[index]) ?? signatures[function.mangled]
                        ?? Test::Test.Coverage.Exception(header: function)
                }
                lines = export.lines(
                    root: root,
                    libraries: directories,
                    excepting: Swift.Set(read.filter { $0.exception == .headerStatic }.map(\.mangled)),
                    uncounted: uncounted,
                    judging: { !Fleet::Fleet.Coverage.isGenerated($0) && !vendored($0) }
                )
                functions = read
            }
            let broken = functions == nil && failed != 0 ? Fleet::Fleet.Coverage.State.broken(output, root: root) : []
            let written = functions?.filter { !Fleet::Fleet.Coverage.isGenerated($0.file) && !vendored($0.file) }
            let judged = written?.filter { $0.exception == nil }
            let exceptions = written?.count { $0.exception != nil } ?? 0
            var state = Fleet::Fleet.Coverage.State(
                functions: written,
                declared: declared,
                broken: broken
            )
            if failed != 0, state == .green { state = .red }
            let never = judged?.count { $0.count == 0 } ?? 0
            let byTarget = Dictionary(grouping: functions ?? [], by: \.target)
            for library in libraries {
                let own = byTarget[library.target] ?? []
                let gone = absent[library.target] ?? []
                if json {
                    for function in own {
                        if let exception = function.exception, !Fleet::Fleet.Coverage.isGenerated(function.file), !vendored(function.file) {
                            print(
                                JSON.object([
                                    ("target", .string(function.target)), ("function", .string(function.name)), ("file", .string(function.file.description)),
                                    ("line", .number(Swift.Int(clamping: function.line.underlying))), ("reason", .string(exception.spelled)), ("state", .string("exception")),
                                ]).serialize()
                            )
                            continue
                        }
                        print(
                            JSON.object([
                                ("target", .string(function.target)), ("function", .string(function.name)), ("file", .string(function.file.description)),
                                ("line", .number(Swift.Int(clamping: function.line.underlying))), ("count", .number(Swift.Int(clamping: function.count))),
                                ("state", .string(function.count > 0 ? "executed" : "never executed")),
                            ]).serialize()
                        )
                    }
                    for declaration in gone {
                        print(
                            JSON.object([("target", .string(library.target)), ("declaration", .string(declaration)), ("state", .string("absent"))])
                                .serialize()
                        )
                    }
                } else {
                    let line = lines[library.target] ?? (0, 0)
                    let skipped = own.count { Fleet::Fleet.Coverage.isGenerated($0.file) }
                    let others = own.count { vendored($0.file) }
                    let foreign = others == 0 ? "" : ", \(others) vendored functions not judged"
                    let carried = own.filter { !Fleet::Fleet.Coverage.isGenerated($0.file) && !vendored($0.file) }
                    let excepted = carried.compactMap { function in function.exception.map { (function, $0.spelled) } }
                    let own = carried.filter { $0.exception == nil }
                    print(
                        "\(library.target): \(own.count { $0.count > 0 }) of \(own.count) functions executed, \(line.covered) of \(line.count) lines; \(gone.count) public declarations not on this platform; \(skipped) generated functions not judged\(foreign), \(excepted.count) exceptions"
                    )
                    for function in own where function.count == 0 {
                        print("    never executed\t\(function.name)\t\(function.file):\(function.line)")
                    }
                    for (function, reason) in excepted {
                        print("    exception\t\(function.name)\t\(function.file):\(function.line)\t\(reason)")
                    }
                    for declaration in gone { print("    absent\t\(declaration)") }
                }
            }
            let total = judged?.count ?? 0
            let covered = lines.values.reduce(0) { $0 &+ $1.covered }
            let count = lines.values.reduce(0) { $0 &+ $1.count }
            let excused = absent.values.joined().count
            if failed != 0 {
                let ending = Fleet.Application.Break.Ending(code: failed, output: output)
                let ended = ending.isKilled ? ending.said : "swift test ended with \(failed)"
                if !broken.isEmpty { Console.Output.error("it depends on \(broken.joined(separator: ", ")), which does not compile\n") }
                Console.Output.error(
                    functions == nil ? "the tests gave no coverage record (\(ended))\n" : ending.isKilled ? "\(ended)\n" : "the tests failed (\(ended))\n"
                )
                for line in Self.failures(output) { Console.Output.error(line + "\n") }
            }
            if json {
                print(
                    JSON.object([
                        ("package", .string(package)), ("state", .string(state.spelled)), ("functions", .number(total)),
                        ("executed", .number(judged?.count { $0.count > 0 } ?? 0)), ("never executed", .number(never)), ("absent", .number(excused)),
                        ("exceptions", .number(exceptions)),
                        ("lines", .number(count)), ("lines executed", .number(covered)), ("tests passed", .bool(failed == 0)),
                        ("targets not measured", .array(outside.map { .string($0) })),
                    ]).serialize()
                )
            } else {
                switch state {
                case .green:
                    print("green: \(total) functions, every one executed; \(covered) of \(count) lines; \(exceptions) exceptions; \(excused) public declarations are not on this platform")

                case .empty:
                    print("empty: \(package) declares no function")

                case .notbuilt:
                    print("notbuilt: \(package) depends on \(broken.joined(separator: ", ")), which does not compile")

                case .red:
                    let measured = Swift.Set((written ?? []).map(\.target))
                    let declaring = Swift.Set(declared.filter { $0.value > 0 }.keys)
                    let unmeasured = libraries.filter { declaring.contains($0.target) && !measured.contains($0.target) }
                    let none = unmeasured.isEmpty ? "" : "; nothing measured in \(unmeasured.map(\.target).joined(separator: ", "))"
                    print(
                        "red: \(never) of \(total) functions never executed; \(covered) of \(count) lines\(none)\(failed != 0 ? "; the tests failed" : "")"
                    )
                }
            }
            return state == .red || state == .notbuilt ? 1 : 0
        }

        static func libraries(
            of manifest: Fleet::Fleet.Counted.Manifest,
            code: [Package.Manifest.Target]
        ) -> [(target: Swift.String, path: Git::Git.Path, excludes: @Sendable (Git::Git.Path) -> Swift.Bool)] {
            let declared = manifest.libraries.map { library in
                (target: library.target, path: library.path, excludes: { @Sendable file in library.excludes(file) })
            }
            let held = Swift.Set(declared.map(\.target))
            let others = code.filter { $0.kind == .regular && !held.contains("\($0.name)") }.compactMap { target in
                let name = "\(target.name)"
                return Git::Git.Path(rawValue: Fleet::Fleet.Counted.Manifest.trimmed(Fleet.Application.Break.Graph.path(of: target))).map { path in
                    let excluded = target.exclude.map(Fleet::Fleet.Counted.Manifest.trimmed)
                    let library = Fleet::Fleet.Counted.Manifest.Library(product: .init(_unchecked: name), target: name, path: path, excluded: excluded)
                    return (target: name, path: path, excludes: { @Sendable file in library.excludes(file) })
                }
            }
            return declared + others
        }

        package static func suites(
            manifest: Swift.String,
            nested: Swift.Bool,
            build: Swift.String
        ) -> [(package: Swift.String, arguments: [Swift.String])] {
            var suites: [(package: Swift.String, arguments: [Swift.String])] = []
            if !nested || manifest.contains("testTarget") {
                suites.append((".", ["--scratch-path", build]))
            }
            if nested {
                suites.append(("Tests", ["--package-path", "Tests", "--scratch-path", "\(build)/tests"]))
            }
            return suites
        }

        static let counting = [
            "--enable-code-coverage",
            "-Xswiftc", "-Xllvm", "-Xswiftc", "-instrprof-atomic-counter-update-all",
            "-Xcc", "-fprofile-update=atomic",
        ]

        static func failures(_ output: Swift.String) -> [Swift.String] {
            let plain = ECMA.`48`.Control.stripping(output)
            let found = Fleet.Application.Sweep.Failures.lines(plain, width: .max)
            return found.isEmpty ? plain.split(separator: "\n").suffix(20).map(Swift.String.init) : found
        }

        static func exports(
            manifest: Swift.String,
            root: Swift.String,
            build: Swift.String,
            running: Swift.Bool = true,
            forked: Swift.Bool? = nil,
            only: Swift.Set<Swift.String>? = nil,
            holding: [Swift.String] = []
        ) async throws(Fleet::Fleet.Error) -> (exports: [JSON], failed: Swift.Int, output: Swift.String, processor: Fleet.Application.Break.Spent) {
            let nested = File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/Tests/Package.swift"))
            let scratch = build.hasPrefix("/") ? build : "\(root)/\(build)"
            let handler = running ? try await Self.handler(in: scratch) : []
            var exports: [JSON] = []
            var failed = 0
            var output = ""
            var processor = Fleet.Application.Break.Spent.zero
            let traits = forked ?? Fleet::Fleet.Repository.forked(at: root) ? [] : ["--enable-all-traits"]
            let sources = try Self.sources(manifest: manifest, root: root, holding: holding)
            for suite in Self.suites(manifest: manifest, nested: nested, build: scratch) where only?.contains(suite.package) ?? true {
                let name = suite.package == "." ? "own" : "tests"
                let raw = "\(scratch)/coverage/raw-\(name)"
                let record = "\(scratch)/coverage/record-\(name).json"
                if running {
                    Fleet.Application.Sweep.remove(record)
                    Fleet.Application.Sweep.remove(raw)
                    try Fleet.Application.Test.Limits.clear(built: suite.package == "." ? scratch : "\(scratch)/tests", .debug)
                    let mirrors = "\(root)/\(suite.package)/\(Fleet.Application.Sweep.Pinned.file)"
                    let mirrored =
                        File(try Fleet.Application.Compose.path(mirrors)).stat.isFile
                        ? ["\(Fleet.Application.Sweep.Pinned.variable)=\(try Fleet.Application.Conformances.absolute(mirrors))"] : []
                    let build = ["env", "-C", root] + mirrored + ["swift", "build"] + suite.arguments + traits
                    let times = "\(scratch)/coverage/times"
                    var ended = try await Fleet.Application.Break.Timed.run(
                        build + ["--build-tests"] + Self.counting + handler,
                        times: times
                    )
                    processor += ended.processor
                    let built = ended.code == 0
                    if built {
                        let first = "\(scratch)/coverage/events-\(name).jsonl"
                        var events = first
                        let test =
                            ["env", "-C", root] + mirrored + ["LLVM_PROFILE_FILE=\(raw)/%m-%p.profraw", "swift", "test", "--skip-build"]
                            + suite.arguments + traits
                        var width = Fleet.Application.Test.width
                        var selected: [Swift.String] = []
                        while true {
                            Fleet.Application.Sweep.remove(events)
                            ended = try await Fleet.Application.Break.Timed.run(
                                test + Fleet.Application.Test.bound(width) + Fleet.Application.Test.events(at: events) + selected,
                                times: times
                            )
                            processor += ended.processor
                            guard ended.code != 0 else { break }
                            let stream = Test::Test.Apple.Stream(try Fleet.Application.Test.Limits.records(events), root: root)
                            guard let again = Self.again(stream, after: width) else { break }
                            Console.Output.error(
                                "rule codes coverage: only the time limit failed \(stream.late.count) tests; they run again, \(again.width) at a time\n"
                            )
                            (width, selected, events) = (again.width, again.selected, "\(first).again")
                        }
                    }
                    if failed == 0 { failed = ended.code }
                    if ended.code != 0 { output += ended.output + "\n" }
                    if built {
                        let located = try await Fleet.Application.Sweep.Lint.run(build + ["--show-bin-path"])
                        let binaries = try Self.binaries(in: located.out.split(separator: "\n").last.map(Swift.String.init) ?? "")
                        if !binaries.isEmpty {
                            let export =
                                ["env", "-C", root, "bash", "-c", Self.export, "bash", raw, record]
                                + binaries.flatMap { ["-object", $0] } + ["-sources"] + sources
                            var exported = try await Fleet.Application.Sweep.Lint.run(export)
                            if exported.code == Self.overflowed {
                                try Self.cap(exported.out.split(separator: "\n").map(Swift.String.init))
                                exported = try await Fleet.Application.Sweep.Lint.run(export)
                            }
                            if exported.code != 0 {
                                Console.Output.error("llvm-cov gave no record: \(exported.err.suffix(2000))\n")
                            }
                        }
                    }
                }
                if File(try Fleet.Application.Compose.path(record)).stat.isFile {
                    exports.append(try Self.parse(record))
                }
            }
            return (exports, failed, output, processor)
        }

        static func again(_ stream: Test::Test.Apple.Stream, after width: Swift.Int) -> (width: Swift.Int, selected: [Swift.String])? {
            guard width > 1, !stream.isUnended, !stream.late.isEmpty, stream.late == stream.failed else { return nil }
            let selected = stream.late.sorted { $0.id < $1.id }.flatMap { ["--filter", $0.filter] }
            return (width > 2 ? 2 : 1, selected)
        }

        static let overflowed = 3

        static func cap(_ profiles: [Swift.String]) throws(Fleet::Fleet.Error) {
            for profile in profiles {
                let file = File(try Fleet.Application.Compose.path(profile))
                try Fleet::Fleet.Error.naming("cannot cap the counters of \(profile)") {
                    guard let capped = Test::Test.Coverage.Profile(capping: try file.read.bytes()) else { return }
                    try file.write.atomic(contentsOf: capped.bytes)
                }
            }
        }

        static let export = """
            raw=$1; record=$2; shift 2
            ls "$raw"/*.profraw > /dev/null 2>&1 || exit 0
            tools=$(swift -print-target-info | sed -n 's/.*"runtimeResourcePath" *: *"\\(.*\\)".*/\\1/p')/../../bin
            "$tools/llvm-profdata" merge -sparse "$raw"/*.profraw -o "$raw/merged.profdata" 2> "$raw/warned"
            merged=$?
            large=$(sed -n 's/^warning: \\(.*\\): excessively large counter value.*/\\1/p' "$raw/warned")
            if [ -n "$large" ]; then printf '%s\\n' "$large"; rm -f "$record"; exit \(overflowed); fi
            cat "$raw/warned" >&2
            [ "$merged" = 0 ] &&
              "$tools/llvm-cov" export -instr-profile="$raw/merged.profdata" --skip-expansions --skip-branches "$@" > "$record" ||
              { rm -f "$record"; exit 1; }
            rm -rf "$raw"
            """

        static func sources(manifest: Swift.String, root: Swift.String, holding: [Swift.String] = []) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let declared =
                Fleet::Fleet.Counted.Manifest(manifest).libraries.map(\.path.description)
                + Fleet::Fleet.Readme.Manifest(manifest).supports + holding
            var found: [Swift.String] = []
            for directory in Swift.Set(declared).sorted() {
                let path = "\(root)/\(directory)"
                if File.System.Stat.exists(at: try Fleet.Application.Compose.path(path)) { found.append(path) }
            }
            return found.isEmpty ? ["\(root)/Sources"] : found
        }

        static func binaries(in directory: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            guard !directory.isEmpty, File.System.Stat.exists(at: try Fleet.Application.Compose.path(directory)) else { return [] }
            var found: [Swift.String] = []
            for name in try Fleet.Application.Sweep.Graph.entries(of: directory).sorted() {
                let binary: Swift.String
                if name.hasSuffix("-test-runner") {
                    binary = "\(directory)/\(name.dropLast("-test-runner".count)).so"
                } else if name.hasSuffix(".xctest") {
                    let bundle = "\(directory)/\(name)"
                    binary =
                        File(try Fleet.Application.Compose.path(bundle)).stat.isFile
                        ? bundle : "\(bundle)/Contents/MacOS/\(name.dropLast(".xctest".count))"
                } else {
                    continue
                }
                if File(try Fleet.Application.Compose.path(binary)).stat.isFile { found.append(binary) }
            }
            return found
        }

        static func handler(in build: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            try Fleet.Application.Compose.make("\(build)/coverage")
            #if os(Linux)
                let (source, object) = ("\(build)/coverage/trap.c", "\(build)/coverage/trap.o")
                try Fleet.Application.Compose.write(Test::Test.Coverage.Trap.source, at: source)
                let compiled = try await Fleet.Application.Sweep.Lint.run(["clang", "-c", "-fPIC", source, "-o", object])
                if compiled.code == 0 { return ([object] + Test::Test.Coverage.Trap.wrapped.map { "--wrap=\($0)" }).flatMap { ["-Xlinker", $0] } }
                Console.Output.error("no handler for traps, so what only an exit test runs reads as never executed: \(compiled.err.prefix(400))\n")
            #endif
            return []
        }

        static func absent(
            _ declarations: [Swift.String: [Source::Source.Swift.Declaration]],
            scratch: Swift.String
        ) async throws(Fleet::Fleet.Error) -> [Swift.String: [Swift.String]] {
            let conditions = Swift.Array(Swift.Set(declarations.values.joined().compactMap(\.condition))).sorted()
            guard !conditions.isEmpty else { return [:] }
            try Fleet.Application.Allocations.create(scratch)
            let file = "\(scratch)/Platform.swift"
            try Fleet.Application.Rename.write(
                Benchmark.Suite.Platform.warnings(conditions, module: "coverage"),
                to: Fleet.Application.Compose.path(file)
            )
            let typed = try await Fleet.Application.Sweep.Lint.run(["swiftc", "-typecheck", file])
            let decided = Benchmark.Suite.Platform.decided(typed.out + typed.err, conditions: conditions, module: "coverage")
            guard decided.count == conditions.count else {
                throw .process("swiftc -typecheck did not decide the platform conditions: \(typed.err.prefix(400))")
            }
            return declarations.mapValues { Benchmark.Suite.Platform.absent($0, decided: decided).sorted() }.filter { !$0.value.isEmpty }
        }

        static func parse(_ path: Swift.String) throws(Fleet::Fleet.Error) -> JSON {
            let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(path))
            do throws(JSON.Error) {
                return try JSON.parse(text)
            } catch {
                throw .filesystem("cannot read the coverage export \(path): \(error)")
            }
        }

        static func demangle(_ mangled: [Swift.String]) async throws(Fleet::Fleet.Error) -> [Swift.String: Swift.String] {
            Test::Test.Coverage.Export.demangled(try await demangled(mangled, []))
        }

        static func demangled(_ mangled: [Swift.String], _ flags: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String {
            var output = ""
            var left = mangled[...]
            while !left.isEmpty {
                let chunk = left.prefix(200)
                left = left.dropFirst(200)
                let read = try await Fleet.Application.Sweep.Lint.run(["swift", "demangle", "--simplified"] + flags + chunk)
                output += read.out + "\n"
            }
            return output
        }
    }
#endif
