#if Command
    package import Command
    import File_System
    import Git
    import Git_Client
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Fork

    extension Fleet.Application.Fork {
        // UNFROZEN: the command will gain options.
        package struct Closure: Sendable, Command::Command.`Protocol` {
            package var upstream: Swift.String
            package var noticed: Swift.String
            package var work: Swift.String
            package var inventory: Swift.String

            package init(
                upstream: Swift.String = "",
                noticed: Swift.String = "",
                work: Swift.String = "",
                inventory: Swift.String = ""
            ) {
                self.upstream = upstream
                self.noticed = noticed
                self.work = work
                self.inventory = inventory
            }
        }
    }

    extension Fleet.Application.Fork.Closure {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "closure",
                abstract: "Print the upstream packages that must be forked before an upstream, bottom-up.",
                discussion: """
                    The upstream is a repository's address, or owner/name on GitHub. The command clones the default \
                    branch of the upstream and of each package beneath it, and reads its Package.swift as text (every \
                    `.package(url:)` counts, also one appended under a condition) and its Swift sources. It judges each \
                    package by F4 of rule.codes' judgements for forks. To fork: a package that users of the one above \
                    it can notice, because a library target re-exports it, imports it publicly or names one of its types \
                    in a public declaration; a type is found by its name, and what the compiler infers is not seen. To \
                    take out: a package that only the own code of the one above it uses; what lies beneath it is not \
                    read. The sources do not tell whether a package's behaviour reaches users, as an issue reporter \
                    they can replace does: state such packages with --noticed. Original: a package that only tests use, \
                    unless \(Fleet.forks) has a fork of it, which the tests then use, or it brings in the original of a \
                    package that is taken as a fork; then it is to fork too. Also original, with the reason: a package whose fork would only \
                    keep the original's code, swift-crypto and swift-certificates of Apple today, unless it brings in the \
                    original of a package that the same one takes as a fork. Not forked: swift-syntax, swift-foundation, swift-testing, swift-docc and swift-docc-plugin. Each \
                    package is printed once, with its strongest use and after what must be forked before it, and is \
                    marked forked when rule.codes' inventory states a fork of it, whatever its name. The name printed for a new \
                    fork is <owner>-<name>, and <name> alone when Apple owns the upstream or its licence is BSD-3. A package that cannot be \
                    read is not judged. An upstream without a fork is refused when its licence is not MIT, Apache 2.0, BSD, ISC, zlib, Unlicense or CC0 \
                    (F1): GPL, LGPL, AGPL and no licence are never forked, and MPL 2.0 or a custom text is a question for the owner. A package to fork with such a \
                    licence may not be forked, and the output then says that the upstream does not qualify either. The exit status is 0 when nothing is left to fork or to judge, 1 otherwise.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.noticed,
                    name: .long(.literal("noticed")),
                    placeholder: "packages",
                    help: .init(abstract: "Packages whose behaviour reaches users, each as owner/name, separated by commas.")
                )
                Command::Command.Option(
                    \.work,
                    name: .long(.literal("work")),
                    placeholder: "directory",
                    help: .init(abstract: "Where the upstream gets a directory for the clones (default: under TMPDIR).")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "path",
                    help: .init(abstract: Fleet.Inventory.help)
                )
                Command::Command.Positional<Self, Swift.String>(
                    \.upstream,
                    name: "upstream",
                    placeholder: "upstream",
                    help: .init(abstract: "The upstream: a repository's address, or owner/name on GitHub.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            guard let upstream = Fleet::Fleet.Fork.Closure.Upstream(self.upstream) else {
                throw .configuration("cannot read the upstream \(self.upstream); expected owner/name or a repository's address")
            }
            var noticed: Swift.Set<Fleet::Fleet.Fork.Closure.Upstream> = []
            for name in self.noticed.split(separator: ",") {
                guard let package = Fleet::Fleet.Fork.Closure.Upstream(Swift.String(name)) else {
                    throw .configuration("cannot read the package \(name) of --noticed; expected owner/name")
                }
                noticed.insert(package)
            }
            let stated = noticed
            let inventory = try await Fleet.Inventory.obtain(self.inventory)
            let forks = Fleet::Fleet.Fork.Closure.forks(in: inventory)
            let work = try Fleet.Application.Fork.work(self.work, tool: "closure", for: upstream.repository.description)
            let closure = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                guard let root = Self.package(upstream, in: work) else {
                    throw .repository("cannot clone \(upstream.address) and read its Package.swift")
                }
                if forks[upstream] == nil, let refusal = Fleet::Fleet.Fork.Licence(text: root.licence).refusal {
                    throw .configuration("\(upstream.repository) does not qualify as an upstream: \(refusal)")
                }
                return Fleet::Fleet.Fork.Closure(
                    upstream: upstream,
                    noticed: stated,
                    package: { $0 == upstream ? root : Self.package($0, in: work) },
                    fork: { forks[$0] }
                )
            }
            print(closure.report)
            Process.Exit.normal(closure.wanted.isEmpty ? 0 : 1)
        }
    }

    extension Fleet.Application.Fork.Closure {
        static func package(_ upstream: Fleet::Fleet.Fork.Closure.Upstream, in work: Swift.String) -> Fleet::Fleet.Fork.Closure.Package? {
            let clone = "\(work)/\(upstream.owner)-\(upstream.name)"
            Fleet.Application.Sweep.remove(clone)
            defer { Fleet.Application.Sweep.remove(clone) }
            do {
                try Git.Client().clone(upstream.address, depth: .one, to: try Fleet.Application.Compose.path(clone))
                let manifest = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(clone)/Package.swift"))
                let files = try Fleet.Application.Fork.Own.sources(of: clone, under: "")
                let licences = try Fleet.Application.Sweep.Graph.entries(of: clone).filter { entry in
                    ["license", "licence", "copying"].contains { entry.lowercased().hasPrefix($0) }
                }
                return .init(
                    manifest: manifest,
                    files: files.reduce(into: [:]) { $0[$1.path] = $1.text },
                    licence: licences.sorted().compactMap { Fleet.CI.Command.text(atPath: "\(clone)/\($0)") }.joined(separator: "\n")
                )
            } catch {
                return nil
            }
        }
    }
#endif
