#if Command
    package import Command
    import Product_Macro
    package import Fleet

    extension Fleet.Application.Release {
        @Memberwise
        package struct Copy: Sendable, Command::Command.`Protocol` {
            package var list: Swift.String = ""
            package var into: Swift.String = "release"
            package var site: Swift.String = "https://github.com"
        }
    }

    extension Fleet.Application.Release.Copy {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "copy",
                abstract: "Make bare copies of the commits of a list, in their release form, with their versions as tags.",
                discussion: """
                    --list is the snapshot.json that rule codes tag writes. For each row the command fetches the commit, \
                    writes the release form of its manifests and README as one commit on top of it, and makes the bare \
                    repository <into>/copies/rule-codes/<name>, whose main is the commit of the list and whose tag, the row's \
                    version, is the release commit. The same list always gives the same commits. A row rule codes release check refuses is \
                    not copied and is named. Nothing leaves this machine. The exit status is 0 when every row was copied, \
                    1 when one was not, 2 when the command could not do its work.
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
                    help: .init(abstract: "The directory the checkouts and the copies go into (default: release).")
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
            await Fleet.Application.Release.ended("copy") { () async throws(Fleet::Fleet.Error) in try await command.copied() }
        }

        func copied() async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let root = try Fleet.Application.Tag.root(into)
            let derived = try await Fleet.Application.Release.Derived(try Fleet.Application.Release.list(at: list), in: root, site: site)
            let copies = "\(root)/copies"
            Fleet.Application.Sweep.remove(copies)
            for step in derived.steps where derived.refusals[step.name] == nil {
                try await Self.create(step, from: "\(root)/fleet/\(step.name)", in: copies)
                _ = try await Fleet.Application.Release.Derived.git(
                    ["-C", "\(root)/fleet/\(step.name)", "push", "--quiet", "\(copies)/\(Fleet.organization)/\(step.name)", "\(step.release):refs/tags/\(step.version)"]
                )
            }
            for (name, refusals) in derived.refusals.sorted(by: { $0.key < $1.key }) {
                for refusal in refusals { print("\(name)\tnot copied\t\(refusal)") }
            }
            print("copied \(derived.steps.count - derived.refusals.count), refused \(derived.refusals.count), in \(copies)")
            return derived.refusals.isEmpty
        }

        static func create(_ step: Fleet.Application.Release.Step, from checkout: Swift.String, in copies: Swift.String) async throws(Fleet::Fleet.Error) {
            let copy = "\(copies)/\(Fleet.organization)/\(step.name)"
            try Fleet.Application.Compose.make(copy)
            _ = try await Fleet.Application.Release.Derived.git(["init", "--quiet", "--bare", "--initial-branch", "main", copy])
            _ = try await Fleet.Application.Release.Derived.git(["-C", copy, "config", "receive.shallowUpdate", "true"])
            _ = try await Fleet.Application.Release.Derived.git(["-C", checkout, "push", "--quiet", copy, "\(step.sha):refs/heads/main"])
        }
    }
#endif
