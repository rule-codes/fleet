#if Command
    internal import Cardinal
    internal import Test
    internal import Test_Coverage
    internal import Source
    internal import Source_Swift
    package import Command
    import Console
    import File_System
    import Git
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Counted
    import Fleet_Laws
    import Fleet_Readme

    extension Fleet.Application {
        package struct Laws: Sendable, Command::Command.`Protocol` {
            package var build: Swift.String
            package var built: Swift.Bool
            package var json: Swift.Bool

            package init(build: Swift.String = ".build", built: Swift.Bool = false, json: Swift.Bool = false) {
                self.build = build
                self.built = built
                self.json = json
            }
        }
    }

    extension Fleet.Application.Laws {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "laws",
                abstract: "Say which public protocols of the package have no law function, and which law functions its tests never run.",
                discussion: """
                    Run it in a package directory. A protocol is judged when a library target \
                    declares it public, so that a type of another package can conform to it; one behind @_spi, and one \
                    whose name begins with an underscore and has no public alias, is not. One with no requirement but associated \
                    types, its own or inherited, is counted as not judged, because the compiler already checks all a law could: a \
                    function, property, initializer or subscript requirement needs a law, and so does refining a protocol the \
                    package does not declare, other than AnyObject, BitwiseCopyable, Copyable, Escapable, Sendable and \
                    SendableMetatype. A law function is what the \
                    README lists under Laws: a public function of a Test Support target whose result names Violation, \
                    or a public static function returning Bool in a type named Laws. A protocol has laws when a law \
                    function names it in its generic parameters, its parameters or its where clause, or in those of \
                    the types it names or stands in, or when it takes the @Interface type that answers for the protocol, \
                    itself or in a stored property of a Test Support type, and with it the protocols of the @Interface types that its \
                    Interface protocol requires as properties, and theirs; a law of a protocol that refines it is not one, because not \
                    every conforming type can run it. A type written through a public typealias of a dependency is the \
                    type it names. A law function ran when the tests executed it, by the record rule \
                    codes coverage reads; one under a platform condition that does not hold here is absent and not \
                    judged. With --built it reads the record rule codes coverage left in the build directory and runs \
                    no test. It prints each protocol without a law function and each law function no test runs, with \
                    its file and line, and a last line with the state: green when there is none, red when there is \
                    one, empty when the libraries have no protocol to judge. --json prints instead one JSON object per \
                    protocol (protocol, file, line, laws, state with laws, without laws or not judged), one per law function (law, \
                    file, line, protocols, count, state executed, never executed or absent), and last the package's \
                    state with its totals. The exit status is 0 when green or empty, 1 when red, and 2 when it could \
                    not run or the tests failed.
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
                    \.built,
                    name: .long(.literal("built")),
                    help: .init(abstract: "Read the coverage record that rule codes coverage left in the build directory.")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "Print one JSON object per protocol and per law function, and for the package.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try await judged()
            } catch {
                Console.Output.error("rule codes laws: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func judged() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let root = try Fleet.Application.Conformances.absolute(".")
            let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("Package.swift"))
            let manifest = Fleet::Fleet.Counted.Manifest(text)
            guard let package = manifest.name else { throw .configuration("Package.swift names no package") }
            let supports = Fleet::Fleet.Readme.Manifest(text).supports
            let sources = try Self.sources(under: supports)
            let libraries = try Self.sources(under: manifest.libraries.map(\.path.description))
            var laws = Fleet::Fleet.Laws(supports: sources, libraries: libraries)
            var measured: [Test::Test.Coverage.Function] = []
            var absent: Swift.Set<Swift.String> = []
            if !laws.protocols.isEmpty, !laws.functions.isEmpty {
                let read = try await Fleet.Application.Coverage.exports(manifest: text, root: root, build: build, running: !built)
                guard read.failed == 0 else {
                    throw .unmeasured("the tests failed (swift test ended with \(read.failed)): \(Fleet.Application.Conformances.tail(read.output))")
                }
                guard !read.exports.isEmpty else { throw .unmeasured("the tests gave no coverage record") }
                measured = Test::Test.Coverage.Export(read.exports)
                    .functions(root: root, libraries: supports.map { (target: $0, directory: "\(root)/\($0)") })
                let scratch = build.hasPrefix("/") ? build : "\(root)/\(build)"
                laws = Fleet::Fleet.Laws(
                    supports: sources,
                    libraries: libraries,
                    dependencies: try Self.dependencies(in: ["\(scratch)/checkouts", "\(scratch)/tests/checkouts"])
                )
                let traits = Swift.Set(manifest.traits)
                let declared = sources.flatMap { Source::Source.Swift.declarations(in: $0.text, traits: traits) }
                absent = Swift.Set(try await Fleet.Application.Coverage.absent(["": declared], scratch: "\(build)/laws").values.joined())
            }
            let counted = laws.functions.map { (law: $0, count: $0.count(in: measured) ?? 0) }
            let executed = Swift.Set(counted.filter { $0.count > 0 }.map(\.law))
            let verdict = Fleet::Fleet.Laws.Verdict(laws, absent: absent, executed: executed.contains)
            show(laws, verdict, counted: counted, package: package)
            return verdict.state == .red ? 1 : 0
        }

        private func show(_ laws: Fleet::Fleet.Laws, _ verdict: Fleet::Fleet.Laws.Verdict, counted: [(law: Fleet::Fleet.Laws.Function, count: Cardinal)], package: Swift.String) {
            let judged = verdict.state == .empty ? [] : counted
            guard json else {
                for subject in verdict.lawless { print("without laws\t\(subject.name)\t\(subject.file):\(subject.line)") }
                for law in verdict.unrun { print("never executed\t\(law.name)\t\(law.file):\(law.line)") }
                for law in verdict.absent { print("absent\t\(law.name)\t\(law.file):\(law.line)") }
                let unjudged = laws.unjudged.count
                switch verdict.state {
                case .empty: print("empty: \(package) has no public protocol to judge, \(unjudged) not judged")

                case .green, .red:
                    print(
                        "\(verdict.state.rawValue): \(verdict.lawless.count) of \(laws.protocols.count) protocols have no law function; \(verdict.unrun.count) of \(judged.count) law functions never executed, \(verdict.absent.count) absent on this platform; \(unjudged) protocols not judged"
                    )
                }
                return
            }
            let lawless = Swift.Set(verdict.lawless)
            for subject in laws.protocols {
                print(
                    JSON.object([
                        ("protocol", .string(subject.name)), ("file", .string(subject.file.description)), ("line", .number(subject.line)),
                        ("laws", .number(laws.laws(of: subject).count)), ("state", .string(lawless.contains(subject) ? "without laws" : "with laws")),
                    ]).serialize()
                )
            }
            for subject in laws.unjudged {
                print(
                    JSON.object([
                        ("protocol", .string(subject.name)), ("file", .string(subject.file.description)), ("line", .number(subject.line)),
                        ("laws", .number(laws.laws(of: subject).count)), ("state", .string("not judged")),
                    ]).serialize()
                )
            }
            let absent = Swift.Set(verdict.absent)
            for (law, count) in judged {
                let state = count > 0 ? "executed" : absent.contains(law) ? "absent" : "never executed"
                print(
                    JSON.object([
                        ("law", .string(law.name)), ("file", .string(law.file.description)), ("line", .number(law.line)),
                        ("protocols", .array(law.protocols.map { .string($0) })), ("count", .number(Swift.Int(clamping: count))), ("state", .string(state)),
                    ]).serialize()
                )
            }
            print(
                JSON.object([
                    ("package", .string(package)), ("state", .string(verdict.state.rawValue)), ("protocols", .number(laws.protocols.count)),
                    ("without laws", .number(verdict.lawless.count)), ("not judged", .number(laws.unjudged.count)), ("laws", .number(judged.count)),
                    ("never executed", .number(verdict.unrun.count)), ("absent", .number(verdict.absent.count)),
                ]).serialize()
            )
        }

        static func dependencies(in folders: [Swift.String]) throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Laws.Source] {
            var sources: [Fleet::Fleet.Laws.Source] = []
            for folder in folders where File.System.Stat.exists(at: try Fleet.Application.Compose.path(folder)) {
                for checkout in try Fleet.Application.Sweep.Graph.entries(of: folder).sorted() {
                    let directory = "\(folder)/\(checkout)/Sources"
                    guard File.System.Stat.exists(at: try Fleet.Application.Compose.path(directory)) else { continue }
                    for file in try Fleet.Application.Allocations.swiftFiles(under: directory) {
                        let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                        guard let path = Git.Path(rawValue: "\(checkout)/Sources\(file.dropFirst(directory.count))") else {
                            throw .configuration("\(file) is no path inside \(directory)")
                        }
                        sources.append((path, text))
                    }
                }
            }
            return sources
        }

        static func sources(under directories: [Swift.String]) throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Laws.Source] {
            var sources: [Fleet::Fleet.Laws.Source] = []
            for directory in directories {
                for file in try Fleet.Application.Allocations.swiftFiles(under: directory) {
                    let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                    guard let path = Git.Path(rawValue: file) else {
                        throw .configuration("\(file) is no path inside the package")
                    }
                    sources.append((path, text))
                }
            }
            return sources
        }
    }
#endif
