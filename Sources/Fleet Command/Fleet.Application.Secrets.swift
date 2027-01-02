#if Command
    package import Command
    import Console
    import File_System
    import JSON
    import Object_Code
    import Process
    import Process_Current
    package import Fleet

    extension Fleet.Application {
        package struct Secrets: Sendable, Command::Command.`Protocol` {
            package var build: Swift.String
            package var all: Swift.Bool
            package var json: Swift.Bool
            package var run: Swift.Bool
            package var filter: Swift.String
            package var unread: Swift.Bool

            package init(
                build: Swift.String = ".build",
                all: Swift.Bool = false,
                json: Swift.Bool = false,
                run: Swift.Bool = false,
                filter: Swift.String = "",
                unread: Swift.Bool = false
            ) {
                self.build = build
                self.all = all
                self.json = json
                self.run = run
                self.filter = filter
                self.unread = unread
            }
        }
    }

    extension Fleet.Application.Secrets {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "secrets",
                abstract: "Say where a release build takes a step that depends on a secret.",
                discussion: """
                    Run it in a package directory after `swift build -c release`, on Linux or macOS. It reads the x86-64 \
                    and arm64 ELF and arm64 Mach-O object files of the release build, the package's and its dependencies', \
                    and builds nothing.

                    A function states its secret inputs with CPU.Secret of the package cpu, at its start: \
                    `let key = CPU.Secret.mark(key)` for a word, `CPU.Secret.mark(key.span.bytes)` for the bytes an array \
                    holds. A mark adds no instruction: it records in a section that the linker leaves out which register \
                    holds the secret. `CPU.Secret.release`, of the same shape, states that a value, such as a finished \
                    signature, is no longer secret; each release that a secret reached is shown.

                    Each build folder (one per platform) is checked by itself, and its result names the folder and the Swift \
                    compiler that made it, as its object files say.

                    From each mark in a function of the package it follows the secret through registers, the stack and \
                    memory, and through every call into the package and the packages below it. It names, with function and \
                    line: a branch on a secret, a memory address made from a secret, and a division or a copy whose \
                    time depends on a secret. A branch of which one side only stops the program is named as a trap and \
                    does not fail the check: no run that ends well takes that side. What it cannot follow is named as \
                    unknown and never passes: a call outside the build (the standard library, the C library) or through \
                    a pointer that is given a secret, a pointer with too many origins, a write to the stack without a \
                    visible bound (after it everything above counts as secret, so what follows may be a false alarm), an \
                    instruction it does not know. Where following a function holds more than the check keeps (large code inlined into \
                    a long computation), the check stops and names that function. A function whose result may still hold a secret is said to, and \
                    each function of the build that calls it directly is checked too, with or without a mark of its own.

                    It does not see: speculative execution; power, heat and radiation; the time of a multiplication, \
                    which some processors shorten for small numbers; a compiler of another version or with other options, \
                    whose code can differ, so it holds only for this build; which code runs after a branch on a secret, \
                    beyond naming the branch; two arguments that point to the same memory; a function no mark reaches; \
                    and what another task computes.

                    An async function is followed past each place where it suspends, and into the async functions it awaits. A \
                    secret that is handed to a new task or to an async closure is named as unknown.

                    --all shows the marked functions of every package of the build. --json prints one JSON object per \
                    package shown (package, build, compiler, marked, leaks, unknown, traps, releases, clean), then one per finding \
                    (function, kind, in, line). The exit status is 0 when nothing leaks and nothing is unknown, also when \
                    the package marks no secret; 1 when something does; 2 when the objects could not be read.

                    --run is a second opinion, on Linux, by valgrind's memory check. First build the tests with \
                    `\(Self.building)`: there a mark also tells valgrind that the bytes of the secret are undefined, and a \
                    release that they are defined. The command then runs the package's own tests, those that --filter names or all, \
                    those of each test target, \
                    and shows each branch and address below a call of the package that depended on a secret while they ran, \
                    with the mark the secret came from. A secret that a test got from an earlier call and hands back to the \
                    package is named with that call. Beside each step stands whether the reading of the same build names it too, and after \
                    them what only the reading names; a branch that the reading calls a trap is one here. The reading leaves the objects \
                    of the tests out. On a large package it can take many minutes and gigabytes: --unread runs the tests without it, and \
                    then no step is compared and a trap is a branch. A count that is public is \
                    named all the same where secret bytes are added into the word that holds it, as Swift.Hasher does with its \
                    byte count: memcheck then takes the count for secret too. The run says nothing of code or of a side of a branch that did not run, of a division, and \
                    of the time of a copy. A mark from which nothing was seen is named: another mark hides it, or it \
                    stands on a copy that the code does not use, as the span of an array in registers is; `CPU.Secret.mark(&value)` \
                    marks the value itself. A value that was never set and that no mark marked is unknown and fails, unless \
                    the Swift runtime read its own type metadata, or a destroy the compiler wrote branched on an enum's case \
                    number beside spare bits that are never set: those are named as noise and do not fail. Tests run one at a \
                    time, since valgrind runs one thread at a time. Leaks of memory are not \
                    counted. The exit status is 0 when no step depended on a secret and a marked secret was \
                    seen to arrive somewhere, 1 when not, and 2 when the tests failed or no mark ran.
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
                    \.all,
                    name: .long(.literal("all")),
                    help: .init(abstract: "Show the marked functions of every package of the build.")
                )
                Command::Command.Flag(
                    \.run,
                    name: .long(.literal("run")),
                    help: .init(abstract: "Run the package's tests under valgrind and show the steps that depended on a secret.")
                )
                Command::Command.Option(
                    \.filter,
                    name: .long(.literal("filter")),
                    placeholder: "pattern",
                    help: .init(abstract: "With --run, run only the tests that match, as swift test --filter does.")
                )
                Command::Command.Flag(
                    \.unread,
                    name: .long(.literal("unread")),
                    help: .init(abstract: "With --run, leave out the reading of the build: nothing is compared and a trap is shown as a branch.")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "Print one JSON object per package shown, then one per finding.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try await report() ? 0 : 1
            } catch {
                Console.Output.error("rule codes secrets: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func report() async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let root = try Fleet.Application.Rename.resolved(".")
            let package = Fleet.Application.Allocations.basename("\(root)")
            let paths = try Fleet.Application.Allocations.files(under: "\(build)/out/Intermediates.noindex") { path in
                path.hasSuffix(".o") && Self.folder(of: path) != nil
            }
            guard !paths.isEmpty else {
                throw .configuration("no release object files under \(build)/out/Intermediates.noindex: run swift build -c release first")
            }
            let built = try Fleet.Application.Allocations.built(at: root, objects: paths)
            let folders = Swift.Dictionary(grouping: paths) { Self.folder(of: $0) ?? "" }
            let own = folders.filter { $0.value.contains { Fleet.Application.Allocations.package(of: $0) == built } }
            var isClean = true
            for (folder, paths) in (own.isEmpty ? folders : own).sorted(by: { $0.key < $1.key }) {
                if try await !report(paths.sorted(), in: folder, of: package, built: built) { isClean = false }
            }
            return isClean
        }

        private func report(
            _ paths: [Swift.String],
            in folder: Swift.String,
            of package: Swift.String,
            built: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let paths = run ? paths.filter { !Self.isTest($0) } : paths
            let objects = try paths.map { path throws(Fleet::Fleet.Error) in (label: path, bytes: try Fleet.Application.Allocations.bytes(at: path)) }
            let own = objects.lazy.filter { Fleet.Application.Allocations.package(of: $0.label) == built }
            let origin = Origin(folder: folder, compiler: own.compactMap { Self.compiler(in: $0.bytes) }.first)
            if run, unread { return try await ran(package, from: origin, read: nil) }
            let verdicts: [`Object Code`.Secret.Verdict]
            do throws(`Object Code`.Error) {
                verdicts = try `Object Code`.Secret.verdicts(reading: objects)
            } catch {
                throw .filesystem("cannot read the object files: \(error)")
            }
            let owned = Swift.Dictionary(grouping: verdicts) { verdict in
                let folder = Fleet.Application.Allocations.package(of: verdict.object)
                return folder == built ? package : folder
            }
            let shown = all ? Swift.Set(owned.keys).union([package]).sorted() : [package]
            let mangled = shown.flatMap { owned[$0] ?? [] }.flatMap { verdict in
                [verdict.function] + verdict.findings.flatMap { [$0.function] + Entry.symbols($0.kind) }
            }
            let names = try await Fleet.Application.Coverage.demangle(Swift.Array(Swift.Set(mangled)))
            if run {
                return try await ran(package, from: origin, read: (owned[package] ?? []).flatMap { Entry.entries($0, names: names) })
            }
            for name in shown {
                for line in Self.lines(name, owned[name] ?? [], from: origin, names: names, json: json) { print(line) }
            }
            return shown.allSatisfy { (owned[$0] ?? []).allSatisfy(\.isClean) }
        }
    }

    extension Fleet.Application.Secrets {
        static func lines(
            _ package: Swift.String,
            _ verdicts: [`Object Code`.Secret.Verdict],
            from origin: Origin,
            names: [Swift.String: Swift.String],
            json: Swift.Bool
        ) -> [Swift.String] {
            let entries = verdicts.map { verdict in (verdict: verdict, entries: Entry.entries(verdict, names: names)) }
            let steps = entries.flatMap(\.entries)
            func count(_ kinds: Entry.Kind...) -> Swift.Int { steps.count { kinds.contains($0.kind) } }
            let leaks = count(.branch, .address, .time)
            let clean = verdicts.count(where: \.isClean)
            if json {
                let head = JSON.object([
                    ("package", .string(package)), ("build", .string(origin.folder)), ("compiler", .string(origin.name)), ("marked", .number(verdicts.count)), ("leaks", .number(leaks)),
                    ("unknown", .number(count(.unknown))), ("traps", .number(count(.trap))), ("releases", .number(count(.release))),
                    ("clean", .number(clean)),
                ])
                return [head.serialize()]
                    + entries.flatMap { verdict, entries in
                        entries.map { entry in
                            JSON.object([
                                ("function", .string(names[verdict.function] ?? verdict.function)), ("kind", .string(entry.kind.rawValue)),
                                ("in", .string(entry.function)), ("line", .string(entry.line)), ("what", .string(entry.what)),
                            ]).serialize()
                        }
                    }
            }
            var lines = [
                "\(package) (\(origin.folder), \(origin.name)): \(verdicts.count) functions take a secret; \(leaks) steps depend on it "
                    + "(branch \(count(.branch)), address \(count(.address)), time \(count(.time))); \(count(.unknown)) unknown; "
                    + "\(count(.trap)) traps; \(count(.release)) releases; \(clean) clean"
            ]
            for (verdict, entries) in entries {
                let returned = verdict.escapes ? " [its result may hold a secret]" : ""
                lines.append((names[verdict.function] ?? verdict.function) + returned)
                lines += entries.map { "    \($0.kind.rawValue) \($0.line) in \($0.function)" + ($0.what.isEmpty ? "" : ": \($0.what)") }
            }
            return lines
        }
    }
#endif
