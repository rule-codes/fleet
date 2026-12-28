#if Command
    package import Command
    import Console
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Application {
        package enum Release: Sendable, Command::Command.`Protocol` {
            case check(Check)
            case next(Next)
            case copy(Copy)
            case plan(Plan)
            case make(Make)
            case `try`(Try)
        }
    }

    extension Fleet.Application.Release {
        package static var configuration: Command::Command.Configuration {
            .init(name: "release", abstract: "Work out, check, make and try out versions of packages, on this machine alone.")
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Subcommand.Group {
                    Command::Command.Subcommand.Case(
                        "check",
                        help: .init(abstract: "Say of each commit of a list whether its manifest, in its release form, takes every dependency by a version."),
                        initial: { .init() },
                        map: Self.check
                    )
                    Command::Command.Subcommand.Case(
                        "next",
                        help: .init(abstract: "Say which packages need a new version, which version, and why."),
                        initial: { .init() },
                        map: Self.next
                    )
                    Command::Command.Subcommand.Case(
                        "copy",
                        help: .init(abstract: "Make bare copies of the commits of a list, in their release form, with their versions as tags."),
                        initial: { .init() },
                        map: Self.copy
                    )
                    Command::Command.Subcommand.Case(
                        "plan",
                        help: .init(abstract: "Put the commits of a list in the order their tags are made in, or say why the release may not start."),
                        initial: { .init() },
                        map: Self.plan
                    )
                    Command::Command.Subcommand.Case(
                        "make",
                        help: .init(abstract: "Make the tags of a plan, lowest package first, in bare repositories on this machine."),
                        initial: { .init() },
                        map: Self.make
                    )
                    Command::Command.Subcommand.Case(
                        "try",
                        help: .init(abstract: "Build a new empty project for each package from the lines of that package's README."),
                        initial: { .init() },
                        map: Self.`try`
                    )
                }
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            switch self {
            case .check(var command):
                try await command.run()
                self = .check(command)

            case .next(var command):
                try await command.run()
                self = .next(command)

            case .copy(var command):
                try await command.run()
                self = .copy(command)

            case .plan(var command):
                try await command.run()
                self = .plan(command)

            case .make(var command):
                try await command.run()
                self = .make(command)

            case .`try`(var command):
                try await command.run()
                self = .`try`(command)
            }
        }
    }

    extension Fleet.Application.Release {
        static func list(at file: Swift.String) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.List {
            guard !file.isEmpty else { throw .configuration("give --list, the list of commits as rule codes tag writes it (snapshot.json)") }
            return try Fleet::Fleet.Sweep.List(json: try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(file)))
        }

        static func ended(_ name: Swift.String, _ work: () async throws(Fleet::Fleet.Error) -> Swift.Bool) async {
            do throws(Fleet::Fleet.Error) {
                Process.Exit.normal(try await work() ? 0 : 1)
            } catch {
                Console.Output.error("rule codes release \(name): \(error)\n")
                Process.Exit.normal(2)
            }
        }
    }
#endif
