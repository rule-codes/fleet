#if Command
    package import Command
    import File_System
    import JSON
    import Package
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Readme

    extension Fleet.Application.Release {
        @Memberwise
        package struct Try: Sendable, Command::Command.`Protocol` {
            package var names: [Swift.String] = []
            package var copies: Swift.String = "release/copies"
            package var into: Swift.String = "release/try"
            package var timeout: Fleet.Application.Allocations.Limit = 1800
        }
    }

    extension Fleet.Application.Release.Try {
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
                    with an empty cache and no record of earlier commits, which the projects of one run share. A README without a line to copy, or whose line names a \
                    branch, fails. Two checks run every time: a project that asks for a version that does not exist must not \
                    resolve, and a project that takes all the packages at once must. The command prints one line for each \
                    package, and writes them with the seconds each took to <into>/tried.json; the logs stand in each \
                    <into>/<name>.project. The exit status is 0 when everything is as it should be, 1 when not, 2 when the command could \
                    not do its work.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.copies,
                    name: .long(.literal("copies")),
                    placeholder: "directory",
                    help: .init(abstract: "The bare repositories, as \(Fleet.organization)/<name> (default: release/copies).")
                )
                Command::Command.Option(
                    \.into,
                    name: .long(.literal("into")),
                    placeholder: "directory",
                    help: .init(abstract: "The directory the projects go into, emptied first (default: release/try).")
                )
                Command::Command.Option(
                    \.timeout,
                    name: .long(.literal("timeout")),
                    placeholder: "seconds",
                    help: .init(abstract: "The time one project may take, from 1 to 65535 (default: 1800).")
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

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let command = self
            await Fleet.Application.Release.ended("try") { () async throws(Fleet::Fleet.Error) in try await command.tried() }
        }

        func tried() async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let copies = try Fleet.Application.Tag.root(copies)
            Fleet.Application.Sweep.remove(into)
            let root = try Fleet.Application.Tag.root(into)
            let place = "\(copies)/\(Fleet.organization)"
            let names = names.isEmpty ? try Fleet.Application.Sweep.Graph.entries(of: place).filter { !$0.hasPrefix(".") }.sorted() : names
            try Fleet.Application.Compose.write(Self.redirect(to: place), at: "\(root)/gitconfig")
            let begun = Swift.ContinuousClock.now
            var outcomes: [Outcome] = []
            var steps: [Fleet::Fleet.Readme.Step] = []
            for name in names {
                let started = Swift.ContinuousClock.now
                var failure: Swift.String?
                do throws(Fleet::Fleet.Error) {
                    let step = try Fleet::Fleet.Readme.Step(readme: try await Self.readme(of: "\(place)/\(name)"))
                    guard step.takesVersion else { throw .configuration("the README's line names no version: \(step.package)") }
                    steps.append(step)
                    failure = try await build([step], of: [name], as: name, in: root)
                } catch {
                    failure = "\(error)"
                }
                let outcome = Outcome(name: name, seconds: (Swift.ContinuousClock.now - started).components.seconds, failure: failure)
                print(outcome.line)
                outcomes.append(outcome)
            }
            if let first = names.first {
                let absent = Fleet::Fleet.Readme.Step.absent(from: first)
                let failure = try await resolve([absent], as: "absent version", in: root)
                let expected = failure?.contains("999.0.0") ?? false
                outcomes.append(.init(name: "absent version", seconds: 0, failure: expected ? nil : "a project that asks for \(first) 999.0.0: \(failure ?? "it resolved")"))
                let started = Swift.ContinuousClock.now
                let joint = try await resolve(steps, as: "all at once", in: root)
                outcomes.append(.init(name: "all at once", seconds: (Swift.ContinuousClock.now - started).components.seconds, failure: joint))
                for outcome in outcomes.suffix(2) { print(outcome.line) }
            }
            try Fleet.Application.Compose.write(JSON.array(outcomes.map(\.json)).serialize() + "\n", at: "\(root)/tried.json")
            let failed = outcomes.count { $0.failure != nil }
            print("built \(outcomes.count - failed) of \(outcomes.count), \((Swift.ContinuousClock.now - begun).components.seconds) s")
            return failed == 0
        }

        func whole(_ steps: [Fleet.Application.Release.Step]) async throws(Fleet::Fleet.Error) -> Swift.String? {
            let copies = try Fleet.Application.Tag.root(copies)
            Fleet.Application.Sweep.remove(into)
            let root = try Fleet.Application.Tag.root(into)
            let place = "\(copies)/\(Fleet.organization)"
            try Fleet.Application.Compose.write(Self.redirect(to: place), at: "\(root)/gitconfig")
            var lines: [Fleet::Fleet.Readme.Step] = []
            for step in steps {
                let readme = try await Fleet.Application.Release.Derived.git(["-C", "\(place)/\(step.name)", "show", "refs/tags/\(step.version):README.md"])
                let line: Fleet::Fleet.Readme.Step
                do throws(Fleet::Fleet.Error) { line = try .init(readme: readme) } catch { return "\(step.name): \(error)" }
                guard line.takesVersion else { return "\(step.name): the README's line names no version: \(line.package)" }
                lines.append(line)
            }
            return try await build(lines, of: steps.map(\.name), as: "all at once", in: root)
        }

        static func project(of name: Swift.String, in root: Swift.String) -> Swift.String { "\(root)/\(name).project" }

        static func redirect(to place: Swift.String) -> Swift.String {
            "[url \"file://\(place)/\"]\n\tinsteadOf = https://github.com/\(Fleet.organization)/\n[advice]\n\tdetachedHead = false\n"
        }

        private static func readme(of copy: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            let listed = try await Fleet.Application.Release.Derived.git(["ls-remote", "--tags", copy])
            guard let version = Fleet.Application.Release.versions(in: listed).max() else { throw .repository("\(copy) has no version") }
            return try await Fleet.Application.Release.Derived.git(["-C", copy, "show", "refs/tags/\(version):README.md"])
        }

        private func build(
            _ steps: [Fleet::Fleet.Readme.Step],
            of names: [Swift.String],
            as name: Swift.String,
            in root: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Swift.String? {
            if let failure = try await resolve(steps, as: name, in: root) { return failure }
            let project = Self.project(of: name, in: root)
            let checkouts = zip(steps, names).map { (step: $0, checkout: "\(project)/.build/checkouts/\($1)") }
            try Fleet.Application.Compose.write(try Self.program(taking: checkouts), at: "\(project)/Sources/First/main.swift")
            let failure = try await swift(["build"], in: project, of: root, log: "build")
            Fleet.Application.Sweep.remove("\(project)/.build")
            return failure
        }

        static func program(taking steps: [(step: Fleet::Fleet.Readme.Step, checkout: Swift.String)]) throws(Fleet::Fleet.Error) -> Swift.String {
            var modules: [Swift.String] = []
            for (step, checkout) in steps {
                let products = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(checkout))).manifest.products
                for product in products where step.products.contains(where: { $0.contains("name: \"\(product.name)\"") }) {
                    let named = product.targets.filter { "\($0)" == "\(product.name)" }
                    for target in named.isEmpty ? product.targets : named {
                        let module = Package::Package.Module(of: "\(target)").name
                        if !modules.contains(module) { modules.append(module) }
                    }
                }
            }
            return modules.map { "import \($0)\n" }.joined() + "\nprint(\"built\")\n"
        }

        private func resolve(_ steps: [Fleet::Fleet.Readme.Step], as name: Swift.String, in root: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String? {
            let project = Self.project(of: name, in: root)
            try Fleet.Application.Compose.make("\(project)/Sources/First")
            try Fleet.Application.Compose.write(Fleet::Fleet.Readme.Step.project(taking: steps), at: "\(project)/Package.swift")
            return try await swift(["package", "resolve"], in: project, of: root, log: "resolve")
        }

        private func swift(
            _ arguments: [Swift.String],
            in project: Swift.String,
            of root: Swift.String,
            log: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Swift.String? {
            let ran = try await Fleet.Application.Compose().run(
                [Package.Manager.launcher, "env", "GIT_CONFIG_GLOBAL=\(root)/gitconfig", "GIT_TERMINAL_PROMPT=0", "swift"] + arguments + [
                    "--cache-path", "\(root)/cache", "--security-path", "\(root)/security",
                ],
                shown: "swift \(arguments.joined(separator: " "))",
                in: File.Directory(try Fleet.Application.Compose.path(project)),
                log: "\(project)/\(log).log",
                timeout: .seconds(timeout.seconds)
            )
            guard ran.status != .exited(code: 0) else { return nil }
            let lines = ran.text.split(separator: "\n").filter { $0.contains("error:") }.prefix(3)
            return lines.isEmpty ? "swift \(arguments.joined(separator: " ")) ended \(ran.status)" : lines.joined(separator: " | ")
        }
    }
#endif
