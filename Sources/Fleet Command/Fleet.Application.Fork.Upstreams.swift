#if Command
    package import Command
    import Console
    import Git
    import Git_Client
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition

    extension Fleet.Application.Fork {
        package struct Upstreams: Sendable, Command::Command.`Protocol` {
            package var grew: Swift.String
            package var marks: Swift.String
            package var work: Swift.String
            package var compared: Swift.String

            package init(
                grew: Swift.String = "work/grew.txt",
                marks: Swift.String = "work/compared",
                work: Swift.String = "work",
                compared: Swift.String = "work/compared.txt"
            ) {
                self.grew = grew
                self.marks = marks
                self.work = work
                self.compared = compared
            }
        }
    }

    extension Fleet.Application.Fork.Upstreams {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "upstreams",
                abstract: "Compare each fork that grew with its upstream's newest tag.",
                discussion: """
                    Each line "owner/name matches latest upstream" of --grew (as `rule codes fork grew` writes it) is a fork. \
                    The command clones the fork's main into <work>/forks/<name> and compares it with the upstream's tag \
                    latest, as `rule codes fork surface --tag latest` does, in <work>/surface; the gaps go to \
                    <work>/surface-<name>.jsonl. A fork that was compared gets a mark, <marks>/<name>, that holds \
                    latest; a fork that matches a version older than latest is added to --compared, as its first three words. \
                    A fork that cannot be compared gets a warning and no mark. The exit status is 0.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.grew, name: .long(.literal("grew")), placeholder: "file", help: .init(abstract: "The forks to compare (default: work/grew.txt)."))
                Command::Command.Option(\.marks, name: .long(.literal("marks")), placeholder: "directory", help: .init(abstract: "Where each fork compared gets its mark (default: work/compared)."))
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "Where the clones, builds and gaps go (default: work)."))
                Command::Command.Option(\.compared, name: .long(.literal("compared")), placeholder: "file", help: .init(abstract: "The forks compared with a newer tag (default: work/compared.txt)."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let rows = Fleet.CI.Command.text(atPath: grew).map(Self.rows) ?? []
            var lines = ""
            do throws(Fleet::Fleet.Error) {
                try Fleet.Application.Compose.make("\(work)/forks")
                try Fleet.Application.Compose.make(marks)
            } catch {
                Console.Output.error("rule codes fork upstreams: \(error)\n")
                Process.Exit.normal(2)
            }
            for row in rows {
                let name = Self.name(of: row.repository)
                do throws(Fleet::Fleet.Error) {
                    let checkout = "\(work)/forks/\(name)"
                    try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                        try Self.clone(row.repository, to: checkout)
                    }
                    let surface = Fleet.Application.Fork.Surface(work: "\(work)/surface", tag: row.latest)
                    let checked = try await surface.check(checkout)
                    try Fleet.Application.Compose.write(checked.lines, at: "\(work)/surface-\(name).jsonl")
                    try Fleet.Application.Compose.write(row.latest + "\n", at: "\(marks)/\(name)")
                    if row.latest != row.matches { lines += "\(row.repository) \(row.matches) \(row.latest)\n" }
                } catch {
                    print("::warning::rule codes fork upstreams could not compare \(row.repository) with \(row.latest): \(error)")
                }
            }
            do throws(Fleet::Fleet.Error) {
                try Fleet.Application.Compose.write(lines, at: compared)
            } catch {
                Console.Output.error("rule codes fork upstreams: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        static func name(of repository: Swift.String) -> Swift.String {
            repository.split(separator: "/").last.map(Swift.String.init) ?? repository
        }

        static func rows(_ text: Swift.String) -> [Fleet.Application.Fork.Grew.Row] {
            text.split(separator: "\n").compactMap { line in
                let words = line.split(separator: " ").map(Swift.String.init)
                guard words.count >= 3, words.count <= 4 else { return nil }
                return .init(repository: words[0], matches: words[1], latest: words[2], upstream: words.count == 4 ? words[3] : "")
            }
        }

        static func clone(_ repository: Swift.String, to directory: Swift.String) throws(Fleet::Fleet.Error) {
            Fleet.Application.Sweep.remove(directory)
            let path = try Fleet.Application.Compose.path(directory)
            do throws(Git.Client.Error) {
                try Git.Client().clone("https://github.com/\(repository)", branch: "main", depth: .one, to: path)
            } catch {
                throw .repository("cannot clone \(repository): \(error)")
            }
        }
    }
#endif
