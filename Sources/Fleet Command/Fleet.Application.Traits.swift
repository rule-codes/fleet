#if Command
    package import Command
    import File_System
    import Git
    import Git_Client
    import JSON
    import Package
    import Process
    package import Fleet
    import Fleet_Composition
    package import Rule_Linter_Rule_Manifest

    extension Fleet.Application {
        package struct Traits: Sendable, Command::Command.`Protocol` {
            package var census: Swift.String

            package init(census: Swift.String = "") {
                self.census = census
            }
        }
    }

    extension Fleet.Application.Traits {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "traits",
                abstract: "Write the derived trait set into the manifest in the current directory.",
                discussion: """
                    census derives, for each dependency the manifest declares, the traits behind each product it takes and \
                    the traits it names without need. The command names a trait for each product whose trait the \
                    declaration does not name, and removes each unneeded trait. A declaration without traits keeps its \
                    default traits by naming `default`. Each change is one line; a second run changes nothing. The \
                    derivation is census's at the head it read last: push first, or pass a copy with --census.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.census,
                    name: .long(.literal("census")),
                    placeholder: "file",
                    help: .init(abstract: "A local copy of census's traits of the repository (default: fetched from rule.codes).")
                )
            }
        }

        package static func location(of repository: Swift.String) -> Swift.String {
            "https://rule.codes/repositories/traits.json?repository=\(repository)"
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let root = try Fleet.Application.Rename.resolved(".")
            let manifest = root / File.Path.Component(unchecked: "Package.swift")
            guard File(manifest).stat.isFile else {
                throw .configuration("run it in a package directory; \(root) has no Package.swift")
            }
            let git = Git.Client()
            let remote: Swift.String
            let top: Swift.String
            do throws(Git.Client.Error) {
                remote = try git.remote("origin", at: root)
                top = try git.top(at: root)
            } catch {
                throw .repository("cannot read the Git checkout at \(root): \(error)")
            }
            let repository = "\(try Fleet::Fleet.Repository.origin(remote))"
            let folder = Fleet.Application.Lint.folder(of: "\(root)", in: top)
            let package = folder.isEmpty ? repository : repository + "/" + folder.dropLast()
            let answer = try await Fleet::Fleet.Inventory.text(
                census,
                from: Self.location(of: repository),
                as: "census's traits of \(repository)",
                option: "--census"
            )
            let text = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                try Fleet.Composition.text(at: manifest)
            }
            let (written, lines) = try Self.repaired(text, census: answer, package: package)
            if written != text {
                try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                    try Fleet.Application.Compose.write(written, at: "\(manifest)")
                }
            }
            for line in lines { print(line) }
        }

        package static func repaired(
            _ text: Swift.String,
            census answer: Swift.String,
            package: Swift.String
        ) throws(Fleet::Fleet.Error) -> (text: Swift.String, lines: [Swift.String]) {
            let derivation = try Self.derivation(answer, package: package)
            let (written, changes) = derivation.written(into: text)
            guard !changes.isEmpty else { return (text, ["rule codes traits: \(package): every declaration names its derived traits"]) }
            let lines = changes.map { change in
                "rule codes traits: \(package): \(change.identity): "
                    + (change.added.map { "added \($0)" } + change.removed.map { "removed \($0)" }).joined(separator: ", ")
            }
            return (written, lines)
        }

        package static func derivation(
            _ answer: Swift.String,
            package: Swift.String
        ) throws(Fleet::Fleet.Error) -> Rule_Linter_Rule_Manifest::Manifest.Traits {
            let document: JSON
            do throws(JSON.Error) {
                document = try JSON.parse(answer)
            } catch {
                throw .configuration("census's traits are not JSON: \(error)")
            }
            guard let rows = document.rows(named: "traits") else {
                throw .configuration("census's traits hold no traits array")
            }
            var dependencies: [Rule_Linter_Rule_Manifest::Manifest.Traits.Dependency] = []
            for row in rows {
                guard Swift.String(row["package"] as JSON?)?.lowercased() == package.lowercased(),
                    let identity = Swift.String(row["dependency"] as JSON?)
                else { continue }
                let required = (row["required"].array ?? []).compactMap { requirement -> Rule_Linter_Rule_Manifest::Manifest.Traits.Requirement? in
                    guard let product = Swift.String(requirement["product"] as JSON?) else { return nil }
                    return .init(
                        product: .init(_unchecked: product),
                        target: Swift.String(requirement["target"] as JSON?) ?? product,
                        traits: Swift.Set((requirement["traits"].array ?? []).compactMap { Swift.String($0 as JSON?) }),
                        isNamed: Swift.Bool(requirement["named"]) == true
                    )
                }
                let unneeded = (row["unneeded"].array ?? []).compactMap { Swift.String($0 as JSON?) }
                dependencies.append(.init(identity: identity, required: required, unneeded: unneeded))
            }
            return .init(dependencies: dependencies)
        }
    }
#endif
