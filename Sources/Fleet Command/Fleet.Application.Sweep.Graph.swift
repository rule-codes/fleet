#if Command
    import Fleet_Fanout
    import Async_Fanout
    package import Command
    import Console
    import File_System
    import Git
    import Git_Client
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        package struct Graph: Sendable, Command::Command.`Protocol` {
            package var fleet: Swift.String
            package var heads: Swift.String
            package var inventory: Swift.String

            package init(fleet: Swift.String = "fleet", heads: Swift.String = "work/heads.json", inventory: Swift.String = "") {
                self.fleet = fleet
                self.heads = heads
                self.inventory = inventory
            }
        }
    }

    extension Fleet.Application.Sweep.Graph {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "graph",
                abstract: "Print the graph of the fetched fleet as JSON.",
                discussion: """
                    For each checkout in --fleet that has a Package.swift, by name: its commit from --heads, its class, \
                    platforms and Embedded target from its row in rule.codes' inventory (no platforms is every \
                    platform; the inventory is fetched from rule.codes, or read from --inventory), its Swift files under \
                    Sources and Tests, and the repositories of the fleet its manifests name. The exit status is 0, or 2 \
                    when the fleet, the heads or the inventory could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.fleet,
                    name: .long(.literal("fleet")),
                    placeholder: "directory",
                    help: .init(abstract: "The directory of the checkouts (default: fleet).")
                )
                Command::Command.Option(
                    \.heads,
                    name: .long(.literal("heads")),
                    placeholder: "file",
                    help: .init(abstract: "The sweep's heads (default: work/heads.json).")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "file",
                    help: .init(abstract: Fleet::Fleet.Inventory.help)
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                let nodes = try await Self.nodes(
                    fleet: fleet,
                    heads: try Fleet.Application.Sweep.heads(heads),
                    inventory: try await Fleet::Fleet.Inventory.obtain(inventory)
                )
                print(JSON.array(nodes.map(\.json)).serialize())
            } catch {
                Console.Output.error("rule codes sweep graph: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        static func nodes(
            fleet: Swift.String,
            heads: [Swift.String: Fleet.Application.Sweep.Head],
            inventory: Fleet::Fleet.Inventory
        ) async throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Composition.Plan.Node] {
            var names: [Swift.String] = []
            for name in try Self.entries(of: fleet).sorted()
            where File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(fleet)/\(name)/Package.swift")) {
                names.append(name)
            }
            let organizations = Fleet.organizations + Swift.Set(heads.values.map(\.owner)).subtracting(Fleet.organizations).sorted()
            let renames = Fleet.Application.Sweep.renames(in: heads)
            let read: [Swift.Result<Fleet::Fleet.Composition.Plan.Node, Fleet::Fleet.Error>] = await Async.Fanout().map(names) { name in
                do throws(Fleet::Fleet.Error) {
                    return .success(
                        try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                            try Self.node(
                                name,
                                in: fleet,
                                organizations: organizations,
                                sha: heads[name]?.sha ?? "",
                                renames: renames,
                                row: inventory["\(heads[name]?.owner ?? Fleet.organization)/\(name)"]
                            )
                        }
                    )
                } catch {
                    return .failure(error)
                }
            }
            var nodes: [Fleet::Fleet.Composition.Plan.Node] = []
            for result in read {
                switch result {
                case .success(let node): nodes.append(node)
                case .failure(let error): throw error
                }
            }
            let known = Swift.Set(names)
            return nodes.map { node in
                let among = Sweep::Sweep.Node(content: node.content, dependencies: node.dependencies, nested: node.nested, outside: node.outside)
                    .among(known, organizations: organizations)
                var node = node
                node.dependencies = among.dependencies
                node.nested = among.nested
                node.outside = among.outside
                return node
            }
        }

        static func node(
            _ name: Swift.String,
            in fleet: Swift.String,
            organizations: [Swift.String] = Fleet.organizations,
            sha: Swift.String,
            renames: Fleet::Fleet.Sweep.Renames = .init(),
            row: Fleet::Fleet.Inventory.Row?
        ) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Composition.Plan.Node {
            let root = "\(fleet)/\(name)"
            var manifests: [Swift.String] = []
            for entry in try entries(of: root) where entry.hasPrefix("Package") && entry.hasSuffix(".swift") {
                manifests.append(renames.manifest(try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(root)/\(entry)"))))
            }
            var tested: Swift.String?
            let tests = try Fleet.Application.Compose.path("\(root)/Tests/Package.swift")
            if File.System.Stat.exists(at: tests) {
                tested = renames.manifest(try Fleet::Fleet.Composition.text(at: tests))
            }
            let derived = Sweep::Sweep.Node(
                name: name,
                content: try content(of: sha, in: root, renames: renames),
                manifests: .init(root: manifests, tests: tested),
                organizations: organizations
            )
            return .init(
                name: name,
                kind: row?.kind.flatMap(Fleet::Fleet.Kind.init(name:)),
                files: try swiftFiles(in: root),
                dependencies: derived.dependencies,
                sha: Git::Git.Object.ID(rawValue: sha),
                platforms: row?.platforms ?? [],
                target: row?.embeddedTarget ?? "",
                content: derived.content,
                nested: derived.nested,
                outside: derived.outside,
                differences: row?.differences ?? [],
                baseline: row?.baseline.flatMap(Git::Git.Object.ID.init(rawValue:))
            )
        }

        static func content(of sha: Swift.String, in root: Swift.String, renames: Fleet::Fleet.Sweep.Renames = .init()) throws(Fleet::Fleet.Error) -> Swift.String {
            guard let commit = Git.Object.ID(rawValue: sha) else { return sha }
            return try Fleet.Application.Sweep.Form.content(of: commit, in: root, renames: renames)
        }

        static func entries(of directory: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let path = try Fleet.Application.Compose.path(directory)
            do throws(File.Directory.Contents.Error) {
                return try File.Directory.Contents.list(at: File.Directory(path)).map { Swift.String(lossy: $0.name) }
            } catch {
                throw .filesystem("cannot list \(directory): \(error)")
            }
        }

        static func swiftFiles(in root: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Int {
            var files: [Swift.String] = []
            for directory in ["Sources", "Tests"] where File(try Fleet.Application.Compose.path("\(root)/\(directory)")).stat.isDirectory {
                files += try Fleet.Application.Allocations.files(under: "\(root)/\(directory)") { $0.hasSuffix(".swift") }
            }
            return files.count
        }
    }
#endif
