#if Command
    package import Command
    internal import Version
    package import Fleet
    import Fleet_Policy

    extension Fleet.Application {
        package enum Program: Sendable, Command::Command.`Protocol` {
            case codes(Fleet::Fleet.Application.CLI)
            case version(Fleet::Fleet.Application.Version)
        }
    }

    extension Fleet.Application.Program {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: Fleet::Fleet.Policy.current.binary.product.underlying,
                abstract: "Operate rule.codes and its code fleet.",
                version: Self.version(built: Fleet.Application.Version.built)
            )
        }

        static func version(built: Swift.String) -> Version::Version.Opaque? { built.isEmpty ? nil : .init(built) }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Subcommand.Group {
                    Command::Command.Subcommand.Case(
                        "codes",
                        help: .init(abstract: "Operate the code fleet: compose, lint and ci."),
                        initial: { .init(Fleet.Application.Lint()) },
                        map: Self.codes
                    )
                    Command::Command.Subcommand.Case(
                        "version",
                        help: .init(abstract: "Say which commit this rule was built from, and whether it is main's head."),
                        initial: { .init() },
                        map: Self.version
                    )
                }
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            switch self {
            case .codes(var command):
                try await command.run()
                self = .codes(command)

            case .version(var command):
                try await command.run()
                self = .version(command)
            }
        }
    }
#endif
