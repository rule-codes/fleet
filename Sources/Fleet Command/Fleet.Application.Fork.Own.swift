#if Command
    package import Command
    import File_System
    import Git
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Fork
    import Fleet_Source

    extension Fleet.Application.Fork {
        // UNFROZEN: the command will gain options.
        package struct Own: Sendable, Command::Command.`Protocol` {
            package var directories: [Swift.String]
            package var work: Swift.String
            package var inventory: Swift.String
            package var json: Swift.Bool

            package init(
                directories: [Swift.String] = [],
                work: Swift.String = "",
                inventory: Swift.String = "",
                json: Swift.Bool = false
            ) {
                self.directories = directories
                self.work = work
                self.inventory = inventory
                self.json = json
            }
        }
    }

    extension Fleet.Application.Fork.Own {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "own",
                abstract: "Count the fork's own code beside its upstream's.",
                discussion: """
                    Each directory is the checkout of a fork (default: the current directory). A fork's row in \
                    rule.codes' inventory, found by origin's address, names its upstream and the version it matches; \
                    the command clones the upstream at that version's tag into the work directory. Each Swift file \
                    of both that a target of its package's manifest builds, a test or a plugin apart, is parsed. A declaration is of the package's own unless it is a \
                    typealias, an import (a re-export included) or a one-call forwarder: a function, an initializer, \
                    a subscript or a property whose body is one call or one reference, with `return`, `try` and \
                    `await` around it, or a stored property whose value is one; a setter that assigns one reference \
                    to another forwards too. An extension counts only its members; a type counts its header and its \
                    closing brace, and its members are measured apart; a protocol and any other declaration count \
                    whole. A declaration's lines run from its first token to its last, its comments left out. The \
                    command prints each declaration of the fork's own with its lines, then a line with their count \
                    and lines beside the same two numbers for the upstream. With --json it prints one JSON object \
                    per fork instead. The exit status is 0, or 2 when a fork could not be measured.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.work,
                    name: .long(.literal("work")),
                    placeholder: "directory",
                    help: .init(abstract: "Where each fork gets a directory for its upstream's clone (default: under TMPDIR).")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "path",
                    help: .init(abstract: Fleet.Inventory.help)
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "Print one JSON object per fork.")
                )
                Command::Command.Positional<Self, Swift.String>.Many(
                    \.directories,
                    name: "directories",
                    placeholder: "directory",
                    arity: .atLeast(0),
                    help: .init(abstract: "A fork's checkout (default: the current directory).")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            var unmeasured = false
            for directory in directories.isEmpty ? ["."] : directories {
                do throws(Fleet::Fleet.Error) {
                    print(try await measure(directory))
                } catch {
                    print(Fleet::Fleet.Fork.Own.line(unmeasured: directory, reason: "\(error)"))
                    unmeasured = true
                }
            }
            Process.Exit.normal(unmeasured ? 2 : 0)
        }
    }

    extension Fleet.Application.Fork.Own {
        private func measure(_ directory: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            let (subject, checkout) = try await Fleet.Application.Fork.subject(of: directory, inventory: inventory)
            let work = try Fleet.Application.Fork.work(self.work, tool: "own", for: subject.repository.description)
            let clone = "\(work)/upstream"
            let json = self.json
            return try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                try Fleet.Application.Fork.clone(subject.upstream, at: subject.matches, to: clone)
                defer { Fleet.Application.Sweep.remove(clone) }
                let fork = Fleet::Fleet.Fork.Own(files: try Self.sources(of: checkout))
                let upstream = Fleet::Fleet.Fork.Own(files: try Self.sources(of: clone))
                return json
                    ? Fleet::Fleet.Fork.Own.json(fork: fork, upstream: upstream, of: subject).serialize()
                    : Fleet::Fleet.Fork.Own.report(fork: fork, upstream: upstream, of: subject)
            }
        }

        static func sources(
            of checkout: Swift.String,
            under directory: Swift.String? = nil
        ) throws(Fleet::Fleet.Error) -> [(path: Swift.String, text: Swift.String)] {
            guard let directory else { return try sources(of: checkout, in: try layout(of: checkout)) }
            return try texts(of: try paths(of: checkout, under: directory), in: checkout)
        }

        static func sources(
            of checkout: Swift.String,
            in layout: Fleet::Fleet.Fork.Layout?
        ) throws(Fleet::Fleet.Error) -> [(path: Swift.String, text: Swift.String)] {
            guard let layout else {
                var found: [Swift.String] = []
                for folder in Fleet::Fleet.Source.Surface.folders { found += try paths(of: checkout, under: folder) }
                return try texts(of: found, in: checkout)
            }
            var found: Swift.Set<Swift.String> = []
            for folder in Swift.Set(layout.folders.keys) { found.formUnion(try paths(of: checkout, under: folder)) }
            let read = found.sorted().filter { Git.Path(rawValue: $0).map(layout.reads) == true }
            return try texts(of: read, in: checkout)
        }

        static func layout(of checkout: Swift.String) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Fork.Layout? {
            guard File(try Fleet.Application.Compose.path("\(checkout)/Package.swift")).stat.isFile else { return nil }
            return .init(of: try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(checkout))))
        }

        private static func texts(
            of found: [Swift.String],
            in checkout: Swift.String
        ) throws(Fleet::Fleet.Error) -> [(path: Swift.String, text: Swift.String)] {
            var files: [(path: Swift.String, text: Swift.String)] = []
            for path in found {
                let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(checkout)/\(path)"))
                files.append((path: path, text: text))
            }
            return files
        }

        static func paths(
            of checkout: Swift.String,
            under directory: Swift.String,
            ending suffixes: [Swift.String] = [".swift"]
        ) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let root = try Fleet.Application.Compose.path(directory.isEmpty ? checkout : "\(checkout)/\(directory)")
            guard File(root).stat.isDirectory else { return [] }
            let folder = directory.isEmpty ? "" : directory + "/"
            let prefix = "\(root)/"
            return try Fleet.Application.Allocations.files(under: "\(root)") { suffixes.contains(where: $0.hasSuffix) }.map { folder + $0.dropFirst(prefix.count) }
        }
    }
#endif
