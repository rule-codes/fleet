#if Command
    internal import Test
    internal import Test_Apple_Stream
    package import Command
    import Console
    import File_System
    import Kernel
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Limits
    import Product_Macro

    extension Fleet.Application {
        @Memberwise
        package struct Test: Sendable, Command::Command.`Protocol` {
            package var required: Swift.Bool = false
            package var limits: Swift.Bool = false
            package var json: Swift.Bool = false
            package var built: Swift.String = ""
            package var part: Swift.String = ""
        }
    }

    extension Fleet.Application.Test {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "test",
                abstract: "Build and test the package in the current directory as each repository's CI does.",
                discussion: """
                    In release, with every trait on: when Package.swift declares a test target it first builds the sources \
                    and the tests as rule codes errors does, which names every compile error at once, and stops there when \
                    there is one; then swift test runs what was built. Without a test target it is swift build. After a failed \
                    build it names further errors for at most \(Fleet.Application.Errors.Found.Bound.naming.components.seconds / 60) minutes, and not later than \
                    \(Fleet.Application.Errors.Found.Bound.whole.components.seconds / 60) minutes after its start, and names each target it did not look at. The \
                    second package of tests follows when Tests/Package.swift is there. Each step \
                    writes its output line by line, so a test that hangs leaves a line that names it. The exit status is \
                    that of the first step that fails, or 0.

                    After a run without a failed step it names each test that is declared with @Test in a Swift file that \
                    differs from origin/main and that did not run. A test the run did not contain at all (a trait left off, \
                    a target or the second package of tests left out, an #if that is false) makes the exit status 1, except \
                    in a fork, where it is only named. A test skipped by its own condition is named with that condition's \
                    comment, and the exit status stays as it was. Files of a nested package other than Tests and of a folder \
                    named Fixtures are not read. A file under Tests/Allocations that no target of the manifest holds does not \
                    fail it: rule codes allocations --count compiles and runs those. With --part or --limits it does not judge, and in a checkout without \
                    origin/main it says so.

                    The tests of a package may take \(Fleet::Fleet.Limits.tests.components.seconds / 60) minutes, counted apart from the build. When that time ends, \
                    the test processes are stopped, each test that had begun and not ended is named, and the exit status is \
                    \(Run.late). A test program that ends before its tests did, by a signal for instance, is named with the \
                    tests that had begun and not ended.

                    --part 2/3 builds everything and runs the second of three parts of the tests, so that three \
                    machines share them. A test's part follows from the length of its file's name, so the tests of one file \
                    run on one machine and can share what they build; the first part also runs every test whose name \
                    gives no file, so the parts together run each test once.

                    On Windows it uses SwiftPM's native build system and the short build folders C:/b and C:/t, because \
                    paths and the linker's command are limited there, and it resolves first, again when SwiftPM crashes \
                    (rule-codes/toolchain-issues#90).

                    --required then compares the tests with the tests the package must have (rule-codes/Issues#270). It \
                    reads the public declarations from the symbol graph, which hand-written member satisfies which \
                    protocol, and what each test refers to, from the compiler's index, and prints one line for each \
                    declaration that owes a test: met, elsewhere (a test in another file meets it) or unmet, with the \
                    kind it owes (example, law, round trip, refusal, snapshot) and the file to write it in. A test that \
                    refers to nothing its own source file declares is printed as stray. In a product, package \
                    declarations count too. It counts only: the exit status stays 0.

                    With --built, --required builds and tests nothing: it compares on what a debug build of the tests \
                    already wrote into that build directory, as rule codes coverage --build does (the package of tests \
                    at Tests/Package.swift in its tests folder), and extracts the symbol graphs from the modules there, so \
                    nothing is built a second time.

                    --limits builds the tests and then calls their runners itself, on Linux, one test at a time, and \
                    prints one line for each finding: the rule, what it is about, the file and line where known, and \
                    what to do. T1: the tests of the package use more than \(Fleet::Fleet.Limits.spelled(Fleet::Fleet.Limits.package)) of \
                    processor time, less a run without tests. T2: a test that takes \(Fleet::Fleet.Limits.spelled(Fleet::Fleet.Limits.test)) or more by the clock is run \
                    alone, up to \(Fleet::Fleet.Limits.reruns) times; it is slow when its lowest processor time is over that limit, and it waits when \
                    that time is under half of it. T3: a runner that uses \(Fleet::Fleet.Limits.runaway) s of processor time is stopped. S1: the \
                    compiled tests import a sleep, the real clock, the date, unseeded random numbers, a socket or a \
                    process start, also behind an alias. A target whose name ends in Live Tests is held to T3 only. A finding does not \
                    change the exit status; a failed test or a stopped runner does.

                    --json prints one JSON object per line of either list instead; a line that is not met names its rule \
                    (J1, J2 or J3), and each test whose body has 40 or more characters gets a line with the SHA-256 of that \
                    body's tokens, one space between them, without layout, comments and trailing commas (J4).
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Flag(
                    \.required,
                    name: .long(.literal("required")),
                    help: .init(abstract: "Compare the tests with the tests the package must have; counts only.")
                )
                Command::Command.Option(
                    \.built,
                    name: .long(.literal("built")),
                    placeholder: "directory",
                    help: .init(abstract: "With --required, compare on this build directory; builds and tests nothing.")
                )
                Command::Command.Option(
                    \.part,
                    name: .long(.literal("part")),
                    placeholder: "index/count",
                    help: .init(abstract: "Run this part of the tests only, such as 2/3; at most 10 parts.")
                )
                Command::Command.Flag(
                    \.limits,
                    name: .long(.literal("limits")),
                    help: .init(abstract: "Measure the tests against the limits of rule-codes/Issues#270; reports only.")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "With --required or --limits, print one JSON object per line.")
                )
            }
        }

        package static func steps(
            manifest: Swift.String,
            tests: Swift.Bool,
            limits: Swift.Bool = false,
            forked: Swift.Bool = false,
            part: [Swift.String] = [],
            width: Swift.Int = Self.width,
            windows: Swift.Bool = Self.isWindows
        ) -> [(directory: Swift.String, arguments: [Swift.String])] {
            let release = ["-c", "release", "--enable-all-traits"]
            let testing = ["-c", "release", "-Xswiftc", "-enable-testing"]
            // WHEN TO REMOVE: When the package manager has a stable option for it. This one is experimental, and is checked again at each toolchain update.
            let bounded = ["--skip-build"] + Self.bound(width) + part
            let whole = limits ? [Limits.build] : [Limits.build, ["test"] + release + bounded]
            let original = [["build"] + release, ["build", "--build-tests"] + testing, ["test"] + testing + bounded]
            let test = forked && !limits ? original : whole
            var steps: [(directory: Swift.String, arguments: [Swift.String])] = [(".", ["--version"])]
            for (directory, all) in [(".", manifest.contains("testTarget") ? test : [["build"] + release])] + (tests ? [("Tests", test)] : []) {
                if windows { steps.append((directory, resolve + Self.scratch(for: directory))) }
                let native = Self.native(in: directory, windows: windows)
                steps += all.map { (directory, $0 + native) }
            }
            return steps
        }

        package static var width: Swift.Int { Swift.Int(clamping: CPU.Logical.count.underlying) }

        static let stream = "6.3"

        static func events(at path: Swift.String) -> [Swift.String] {
            ["--event-stream-version", Self.stream, "--event-stream-output-path", path]
        }

        package static func bound(_ width: Swift.Int = Fleet.Application.Test.width) -> [Swift.String] {
            ["--experimental-maximum-parallelization-width", "\(width)"]
        }

        package static var isWindows: Swift.Bool {
            #if os(Windows)
                true
            #else
                false
            #endif
        }

        private static let resolve = ["package", "resolve", "--enable-all-traits"]

        private static func scratch(for directory: Swift.String) -> [Swift.String] {
            ["--scratch-path", directory == "Tests" ? "C:/t" : "C:/b"]
        }

        static func native(in directory: Swift.String, windows: Swift.Bool = Self.isWindows) -> [Swift.String] {
            windows ? ["--build-system", "native"] + Self.scratch(for: directory) : []
        }

        static func crashed(_ code: Swift.Int32) -> Swift.Bool { code < 0 || [127, 132, 139].contains(code) }

        package mutating func validate() throws(Command::Command.Error) {
            guard built.isEmpty || (required && !limits) else {
                throw .validationFailed(reason: "--built goes with --required and not with --limits")
            }
            guard part.isEmpty || Fleet::Fleet.Limits.Part(part) != nil else {
                throw .validationFailed(reason: "--part is an index and a count of at most 10, such as 2/3, not \(part)")
            }
            guard part.isEmpty || (!required && !limits) else {
                throw .validationFailed(reason: "--part goes with neither --required nor --limits")
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            guard built.isEmpty else { return await count() }
            let manifest = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("Package.swift"))
            let tests = File.System.Stat.exists(at: try Fleet.Application.Compose.path("Tests/Package.swift"))
            let started = Swift.ContinuousClock.now
            let forked = Fleet::Fleet.Repository.forked(at: ".")
            let part = Fleet::Fleet.Limits.Part(part)?.arguments ?? []
            var contained: Swift.Set<Test::Test.Apple.Stream.Place> = []
            var skipped: [Test::Test.Apple.Stream.Place: Swift.String] = [:]
            for step in Self.steps(manifest: manifest, tests: tests, limits: limits, forked: forked, part: part) {
                if step.arguments.starts(with: Limits.build) {
                    let found = try await Fleet.Application.Errors.Found(in: step.directory, bound: .init(started: started))
                    found.show()
                    if !found.isClean { Process.Exit.normal(1) }
                    continue
                }
                let shown = (["swift"] + step.arguments).joined(separator: " ")
                Console.Output.error("rule codes test: \(shown) in \(step.directory)\n")
                let (code, programs) = try await Self.finished(step.arguments, in: step.directory)
                for program in programs {
                    contained.formUnion(program.stream.contained.map { place in Unrun.placed(place, from: step.directory) })
                    for (place, comment) in program.stream.skipped { skipped[Unrun.placed(place, from: step.directory)] = comment }
                }
                if code != 0 {
                    Console.Output.error("rule codes test: \(shown) in \(step.directory) exited with \(code)\n")
                    Process.Exit.normal(code)
                }
            }
            if limits { try await measure(directories: (manifest.contains("testTarget") ? ["."] : []) + (tests ? ["Tests"] : [])) }
            if required { await count() }
            guard Unrun.judges(part: self.part, limits: limits) else { return }
            judge(contained: contained, skipped: skipped, forked: forked)
        }

        static func finished(
            _ arguments: [Swift.String],
            in directory: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (code: Swift.Int32, programs: [Fleet::Fleet.Limits.Program]) {
            if arguments.first == "test" {
                let run = try await Run.tests(arguments, in: directory)
                for line in run.lines { Console.Output.error("rule codes test: \(line)\n") }
                return (run.code, run.programs)
            }
            var code = try await Self.swift(arguments, in: directory)
            guard arguments.starts(with: Self.resolve) else { return (code, []) }
            for attempt in 2...4 where Self.crashed(code) {
                Console.Output.error("rule codes test: swift package resolve crashed (\(code)); attempt \(attempt)\n")
                code = try await Self.swift(arguments, in: directory)
            }
            return (code, [])
        }

        private func judge(
            contained: Swift.Set<Test::Test.Apple.Stream.Place>,
            skipped: [Test::Test.Apple.Stream.Place: Swift.String],
            forked: Swift.Bool
        ) {
            do throws(Fleet::Fleet.Error) {
                let declared = try Unrun.declared(at: ".")
                let counting = declared.contains { test in Unrun.isCounting(test.place.source) && !contained.contains(test.place) }
                let holds: ((Swift.String) -> Swift.Bool)? = if counting { try Unrun.holding(at: ".") } else { nil }
                let unrun = Unrun(of: declared, contained: contained, skipped: skipped, holds: holds)
                for line in unrun.lines(forked: forked) { Console.Output.error("rule codes test: \(line)\n") }
                if unrun.fails(forked: forked) { Process.Exit.normal(1) }
            } catch {
                Console.Output.error("rule codes test: tests that did not run are not judged: \(error)\n")
            }
        }

        private func count() async {
            do throws(Fleet::Fleet.Error) {
                try await Required.here(json: json, build: built).report()
            } catch {
                Console.Output.error("rule codes test --required: not counted: \(error)\n")
            }
        }

        private func measure(directories: [Swift.String]) async throws(Fleet::Fleet.Error) {
            var code: Swift.Int32 = 0
            do throws(Fleet::Fleet.Error) {
                let limits = try Limits.here(json: json)
                let package = limits.root.split(separator: "/").suffix(1).joined()
                let measured = try await limits.measured(package: package, directories: directories)
                limits.show(measured.findings)
                code = measured.code
            } catch {
                Console.Output.error("rule codes test --limits: not measured: \(error)\n")
            }
            guard code == 0 else { Process.Exit.normal(code) }
        }

        static func program(_ arguments: [Swift.String]) -> (executable: Swift.String, arguments: [Swift.String]) {
            #if os(Windows)
                (Package::Package.Manager.launcher, ["/c", "swift"] + arguments)
            #else
                ("/bin/sh", ["-c", Self.lines, "sh"] + arguments)
            #endif
        }

        private static let lines = "if command -v stdbuf > /dev/null; then exec stdbuf -oL swift \"$@\" >&2; else exec swift \"$@\" >&2; fi"

        static func swift(_ arguments: [Swift.String], in directory: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let path = try Fleet.Application.Compose.path(directory)
            #if os(Windows)
                let (executable, words) = Self.program(arguments)
                let stdout = Process.Stream.inherit
            #else
                let (executable, words) = ("/bin/bash", ["-c", Fleet.Application.Errors.Found.stamped, "bash"] + arguments)
                let stdout = Process.Stream.pipe
            #endif
            return try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                do throws(Process.Error) {
                    let output = try Fleet.Application.spawn(.init(executable: executable, arguments: words, stdout: stdout, directory: path))
                    switch output.status {
                    case .exited(let value): return value
                    case .signaled(let signal), .stopped(let signal): return Swift.Int32(truncatingIfNeeded: 128 + Swift.Int(signal))
                    }
                } catch {
                    throw .process("cannot run swift \(arguments.prefix(2).joined(separator: " ")): \(error)")
                }
            }
        }
    }
#endif
