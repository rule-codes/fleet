#if Command
    import NIST_FIPS_180
    package import Command
    import Console
    import Git
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct List: Sendable, Command::Command.`Protocol` {
            package var snapshot: Swift.String = ""
            package var replaced: [Swift.String] = []
            package var sweeps: Swift.String = "work/sweeps"
            package var named: Swift.Bool = false
        }
    }

    extension Fleet.Application.Sweep.List {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "list",
                abstract: "Put a list of commits where a sweep can measure it, and print the digest that names it.",
                discussion: """
                    <snapshot> is the snapshot.json that rule codes tag writes: [{"name", "sha", "role"}], the role being \
                    row, released, outside, or package for a package from outside the fleet, which also has the version \
                    the list was resolved with, or none when a manifest holds it by its commit. A repository outside \(Fleet.organization) is named owner/name. --replace \
                    name@commit puts another commit in the place of one, which makes another list. The list is written, \
                    sorted by name, to lists/<digest>.json in --sweeps, a checkout of the branch sweeps, where rule codes \
                    sweep keep pushes it from; the digest is the SHA-256 of that file, so one digest is always one list. \
                    A sweep started with the digest as its input list measures the rows, each package and everything \
                    beneath it at the commits and versions of the list, whatever main does meanwhile. The last line is \
                    the digest. With --named, the digest also goes to lists/named: while that file is there, sweep-outside.yml \
                    compares the list once a day with a fresh resolve. The exit status is 0, or 2 when the list is refused or could not be written.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option<Self, Swift.String>.Many(
                    \.replaced,
                    name: .long(.literal("replace")),
                    placeholder: "name@commit",
                    help: .init(abstract: "Put this commit in the place of the list's. Repeat it.")
                )
                Command::Command.Option(
                    \.sweeps,
                    name: .long(.literal("sweeps")),
                    placeholder: "directory",
                    help: .init(abstract: "A checkout of the branch sweeps (default: work/sweeps).")
                )
                Command::Command.Flag(\.named, name: .long(.literal("named")), help: .init(abstract: "Compare this list once a day with a fresh resolve, in place of the one named before."))
                Command::Command.Positional<Self, Swift.String>(\.snapshot, name: "snapshot", placeholder: "file", help: .init(abstract: "The list, as rule codes tag writes it."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                let list = try listed()
                let file = Sweep::Sweep.List.file(list.digest)
                try Fleet.Application.Compose.make("\(sweeps)/lists")
                try Fleet.Application.Compose.write(list.text, at: "\(sweeps)/\(file)")
                if named { try Fleet.Application.Compose.write(list.digest.hex + "\n", at: "\(sweeps)/lists/named") }
                print("\(list.repositories.count) repositories, \(list.rows.count) of them rows, and \(list.versions.count) packages from outside, in \(sweeps)/\(file)")
                print(list.digest.hex)
            } catch {
                Console.Output.error("rule codes sweep list: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        func listed() throws(Fleet::Fleet.Error) -> Sweep::Sweep.List {
            var list = try Sweep::Sweep.List(parsing: try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(snapshot)))
            for pair in replaced {
                let parts = pair.split(separator: "@", omittingEmptySubsequences: false).map(Swift.String.init)
                guard parts.count == 2, let sha = Git.Object.ID(rawValue: parts[1]) else { throw .configuration("--replace \(pair) is not name@commit") }
                list = try list.replacing(parts[0], with: sha)
            }
            return list
        }
    }
#endif
