#if Command
    package import Command
    import Product_Macro
    package import Fleet

    extension Fleet.Application.Release {
        @Memberwise
        package struct Check: Sendable, Command::Command.`Protocol` {
            package var list: Swift.String = ""
            package var into: Swift.String = "release"
            package var site: Swift.String = "https://github.com"
        }
    }

    extension Fleet.Application.Release.Check {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "check",
                abstract: "Say of each commit of a list whether its manifest, in its release form, takes every dependency by a version.",
                discussion: """
                    --list is the snapshot.json that rule codes tag writes. For each row the command fetches the commit, \
                    writes its manifests and README in their release form to <into>/manifests/<name>, lets SwiftPM read the \
                    manifest and reads every .package(…) in its text besides, for one behind an #if, a trait or a value of \
                    the environment is not in what SwiftPM reads here. A row is refused when a dependency, of this fleet or not, \
                    is named by a branch, a revision or a path, when no tag has the version it names and the list does not \
                    release it, or when README.md has install lines the generator did not write. The command makes no \
                    commit and no tag. The exit status is 0 when every row is accepted, 1 when one is refused, 2 when the \
                    command could not do its work.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.list, name: .long(.literal("list")), placeholder: "file", help: .init(abstract: "The list of commits, as rule codes tag writes it."))
                Command::Command.Option(
                    \.into,
                    name: .long(.literal("into")),
                    placeholder: "directory",
                    help: .init(abstract: "The directory the checkouts and the manifests go into (default: release).")
                )
                Command::Command.Option(
                    \.site,
                    name: .long(.literal("site")),
                    placeholder: "address",
                    help: .init(abstract: "Where the repositories are, as <site>/<owner>/<name> (default: https://github.com).")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let command = self
            await Fleet.Application.Release.ended("check") { () async throws(Fleet::Fleet.Error) in try await command.checked() }
        }

        func checked() async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let derived = try await Fleet.Application.Release.Derived(
                try Fleet.Application.Release.list(at: list),
                in: try Fleet.Application.Tag.root(into),
                site: site,
                deriving: false
            )
            for step in derived.steps {
                guard let refusals = derived.refusals[step.name] else {
                    print("\(step.name) \(step.version)\taccepted")
                    continue
                }
                for refusal in refusals { print("\(step.name) \(step.version)\trefused\t\(refusal)") }
            }
            print("accepted \(derived.steps.count - derived.refusals.count), refused \(derived.refusals.count)")
            return derived.refusals.isEmpty
        }
    }
#endif
