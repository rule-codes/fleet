#if Command
    package import Command
    import File_System
    import JSON
    import Package
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Product_Macro
    package import Rule
    import Rule_Composition
    import Rule_Readme

    extension Rule.Application.Release {
        @Memberwise
        package struct Try: Sendable, Command::Command.`Protocol` {
            package var names: [Swift.String] = []
            package var copies: Swift.String = "release/copies"
            package var into: Swift.String = "release/try"
            package var timeout: Swift.Int?
        }
    }

    extension Rule.Application.Release.Try {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "try",
                abstract: "Build a new empty project for each package from the lines of that package's README.",
                discussion: """
                    --copies is a directory of bare repositories with the versions as tags, as rule codes release copy makes \
                    it. For each package, or each one named, the command reads the README at its newest version, puts the \
                    .package line and every .product line of its install section, with the traits and platforms the README names, in \
                    a new project that imports each product, resolves it without a pin file and builds and links it. git \
                    reads the packages of the copies from there and everything else from its own address; SwiftPM starts \
                    with an empty cache, which the projects of one run share. A README without a line to copy, or whose line names a \
                    branch, fails. Two checks run every time: a project that asks for a version that does not exist must not \
                    resolve, and a project that takes all the packages at once must. The command prints one line for each \
                    package, and writes them with the seconds each took to <into>/tried.json; the logs stand beside the \
                    projects. The exit status is 0 when everything is as it should be, 1 when not, 2 when the command could \
                    not do its work.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.copies, name: .long(.literal("copies")), placeholder: "directory", help: .init(abstract: "The bare repositories, as rule-codes/<name> (default: release/copies)."))
                Command::Command.Option(\.into, name: .long(.literal("into")), placeholder: "directory", help: .init(abstract: "The directory the projects go into, emptied first (default: release/try)."))
                Command::Command.Option(
                    \.timeout,
                    name: .long(.literal("timeout")),
                    placeholder: "seconds",
                    help: .init(abstract: "The time one project may take (default: 1800).")
                )
                Command::Command.Positional<Self, Swift.String>.Many(
                    \.names,
                    name: "names",
                    placeholder: "package",
                    arity: .atLeast(0),
                    help: .init(abstract: "The packages to try (default: every one of the copies).")
                )
            }
        }

        package mutating func run() async throws(Rule::Rule.Error) {
            let command = self
            await Rule.Application.Release.ended("try") { () async throws(Rule::Rule.Error) in try await command.tried() }
        }

        func tried() async throws(Rule::Rule.Error) -> Swift.Bool {
            let copies = try Rule.Application.Tag.root(copies)
            Rule.Application.Sweep.remove(into)
            let root = try Rule.Application.Tag.root(into)
            let place = "\(copies)/\(Rule.organization)"
            let names = names.isEmpty ? try Rule.Application.Sweep.Graph.entries(of: place).filter { !$0.hasPrefix(".") }.sorted() : names
            try Rule.Application.Compose.write(Self.redirect(to: place), at: "\(root)/gitconfig")
            var outcomes: [Outcome] = []
            var steps: [Rule::Rule.Readme.Step] = []
            for name in names {
                let started = Swift.ContinuousClock.now
                var failure: Swift.String?
                do throws(Rule::Rule.Error) {
                    let step = try Rule::Rule.Readme.Step(readme: try await Self.readme(of: "\(place)/\(name)"))
                    guard step.takesVersion else { throw .configuration("the README's line names no version: \(step.package)") }
                    steps.append(step)
                    failure = try await build(step, of: name, in: root)
                } catch {
                    failure = "\(error)"
                }
                let outcome = Outcome(name: name, seconds: (Swift.ContinuousClock.now - started).components.seconds, failure: failure)
                print(outcome.line)
                outcomes.append(outcome)
            }
            if let first = names.first {
                let absent = Rule::Rule.Readme.Step.absent(from: first)
                let failure = try await resolve([absent], as: "absent version", in: root)
                let expected = failure?.contains("999.0.0") ?? false
                outcomes.append(.init(name: "absent version", seconds: 0, failure: expected ? nil : "a project that asks for \(first) 999.0.0: \(failure ?? "it resolved")"))
                let started = Swift.ContinuousClock.now
                let joint = try await resolve(steps, as: "all at once", in: root)
                outcomes.append(.init(name: "all at once", seconds: (Swift.ContinuousClock.now - started).components.seconds, failure: joint))
                for outcome in outcomes.suffix(2) { print(outcome.line) }
            }
            try Rule.Application.Compose.write(JSON.array(outcomes.map(\.json)).serialize() + "\n", at: "\(root)/tried.json")
            let failed = outcomes.count { $0.failure != nil }
            print("built \(outcomes.count - failed) of \(outcomes.count), \(outcomes.map(\.seconds).reduce(0, +)) s")
            return failed == 0
        }

        static func redirect(to place: Swift.String) -> Swift.String {
            "[url \"file://\(place)/\"]\n\tinsteadOf = https://github.com/\(Rule.organization)/\n[advice]\n\tdetachedHead = false\n"
        }

        private static func readme(of copy: Swift.String) async throws(Rule::Rule.Error) -> Swift.String {
            let listed = try await Rule.Application.Release.Derived.git(["ls-remote", "--tags", copy])
            guard let version = Rule.Application.Release.versions(in: listed).max() else { throw .repository("\(copy) has no version") }
            return try await Rule.Application.Release.Derived.git(["-C", copy, "show", "refs/tags/\(version):README.md"])
        }

        private func build(_ step: Rule::Rule.Readme.Step, of name: Swift.String, in root: Swift.String) async throws(Rule::Rule.Error) -> Swift.String? {
            if let failure = try await resolve([step], as: name, in: root) { return failure }
            let project = "\(root)/\(name)"
            let checkout = File.Directory(try Rule.Application.Compose.path("\(project)/.build/checkouts/\(name)"))
            let products = try Rule::Rule.Composition.Member(checkout: checkout).manifest.products
            var modules: [Swift.String] = []
            for product in products where step.products.contains(where: { $0.contains("name: \"\(product.name)\"") }) {
                let named = product.targets.filter { "\($0)" == "\(product.name)" }
                for target in named.isEmpty ? product.targets : named {
                    let module = Package::Package.Module(of: "\(target)").name
                    if !modules.contains(module) { modules.append(module) }
                }
            }
            try Rule.Application.Compose.write(modules.map { "import \($0)\n" }.joined() + "\nprint(\"built\")\n", at: "\(project)/Sources/First/main.swift")
            return try await swift(["build"], in: project, of: root, log: "build")
        }

        private func resolve(_ steps: [Rule::Rule.Readme.Step], as name: Swift.String, in root: Swift.String) async throws(Rule::Rule.Error) -> Swift.String? {
            let project = "\(root)/\(name)"
            try Rule.Application.Compose.make("\(project)/Sources/First")
            try Rule.Application.Compose.write("print(\"resolved\")\n", at: "\(project)/Sources/First/main.swift")
            try Rule.Application.Compose.write(Rule::Rule.Readme.Step.project(taking: steps), at: "\(project)/Package.swift")
            return try await swift(["package", "resolve"], in: project, of: root, log: "resolve")
        }

        private func swift(
            _ arguments: [Swift.String],
            in project: Swift.String,
            of root: Swift.String,
            log: Swift.String
        ) async throws(Rule::Rule.Error) -> Swift.String? {
            let ran = try await Rule.Application.Compose().run(
                [Package.Manager.launcher, "env", "GIT_CONFIG_GLOBAL=\(root)/gitconfig", "GIT_TERMINAL_PROMPT=0", "swift"] + arguments + ["--cache-path", "\(root)/cache"],
                shown: "swift \(arguments.joined(separator: " "))",
                in: File.Directory(try Rule.Application.Compose.path(project)),
                log: "\(project)/\(log).log",
                timeout: .seconds(timeout ?? 1800)
            )
            guard ran.status != .exited(code: 0) else { return nil }
            let lines = ran.text.split(separator: "\n").filter { $0.contains("error:") }.prefix(3)
            return lines.isEmpty ? "swift \(arguments.joined(separator: " ")) ended \(ran.status)" : lines.joined(separator: " | ")
        }
    }
#endif
