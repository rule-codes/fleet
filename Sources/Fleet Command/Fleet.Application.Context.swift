#if Command
    package import Command
    import Environment
    import File_System
    import Git
    import Git_Client
    import Guidance
    import Lint_Place
    import Lint_Rule_Scope
    import SwiftParser
    import Process
    import Process_Current
    package import Fleet
    package import Fleet_Checkout
    import Fleet_Checkout_Answer
    import Fleet_Linter_Catalog
    import Fleet_Manifest
    import Package_Manager_Syntax

    extension Fleet.Application {
        package struct Context: Sendable, Command::Command.`Protocol` {
            package var paths: [Swift.String]
            package var targets: [Swift.String]
            package var kinds: [Swift.String]
            package var part: Swift.String

            package init(paths: [Swift.String] = [], targets: [Swift.String] = [], kinds: [Swift.String] = [], part: Swift.String = "") {
                self.paths = paths
                self.targets = targets
                self.kinds = kinds
                self.part = part
            }
        }
    }

    extension Fleet.Application.Context {
        package static let location: Swift.String = "https://rule.codes/guidance.json"

        package static let variable: Swift.String = "RULE_GUIDANCE"

        package static let bound: Swift.Int = 28_000

        package static let unchecked: Swift.String = "# Rules no tool checks: hold them in mind"

        package static let checked: Swift.String = "# Rules a tool checks: `rule codes lint` reports a breach"

        package static var configuration: Command::Command.Configuration {
            .init(
                name: "context",
                abstract: "Print what to know before the work in the current checkout: the rules no tool checks, then the rules rule codes lint checks.",
                discussion: """
                    Run it anywhere in a Git checkout. The repository is the one that origin names; the package is the \
                    nearest Package.swift at or above the current directory, or above the first path given, inside the checkout. \
                    The work is what you state: the paths you will write, from which target and kind of file are read, \
                    --target and --kind, each any number of times. When you state nothing, it is the Swift files that \
                    differ from where the branch left origin/main; when there are none either, it is every kind of file, \
                    and the package's targets are named. The second line of the output says which of the three it was. \
                    The first group is the rules no tool checks, the judgement texts of rule.codes that fit: it asks \(location), or the address \
                    that \(variable) holds, with the repository, the manifest's direct dependencies, the targets and the \
                    kinds, and what the manifest says: the kind of leaf, whether the package has a store, and for each \
                    target its own packages, its reach and the target it tests (printed under the work, and sent when \
                    the address reads them). It prints, each under its id with the facts that made it fit, the guides and the parts at home for the work, \
                    and each part by word whose word the stated or changed files hold, each with the judgements of another text \
                    that it names. Every other part in scope is named in one line with its words; --part <id> prints one. With \
                    --target and --kind and no path, no file is read. Then come the parts that were not sent and why, and the parts that could not be judged because the public census states no class \
                    for the repository. It ends with the rules whose check is wanted and does not exist \
                    yet, each with its statement, its fix and the issue that asks for the check. The second group is the rules a tool checks, the lint rules for those kinds of file, one line \
                    each, as `rule codes lint` judges this package. When both are over \(bound) characters together, \
                    the second is counted and the command that prints it is named. --part texts (the first group) or --part rules \
                    (the second) prints that group alone, whatever its size. When the address does not answer, the output says that no \
                    guidance was received, still prints the second group, and the exit status is 1.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option<Self, Swift.String>.Many(
                    \.targets,
                    name: .long(.literal("target")),
                    placeholder: "name",
                    help: .init(abstract: "A target the session will write. Repeat it.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.kinds,
                    name: .long(.literal("kind")),
                    placeholder: "manifest|source|test",
                    help: .init(abstract: "A kind of file the session will write. Repeat it.")
                )
                Command::Command.Option(
                    \.part,
                    name: .long(.literal("part")),
                    placeholder: "texts|rules|id",
                    help: .init(abstract: "Print only the rules no tool checks (texts), or only the rules a tool checks (rules), or one part of the texts by its id, whatever the size.")
                )
                Command::Command.Positional<Self, Swift.String>.Many(
                    \.paths,
                    name: "paths",
                    placeholder: "path",
                    help: .init(abstract: "A file or folder the session will write; it need not exist yet.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let address = Environment.read(Self.variable).flatMap { $0.isEmpty ? nil : $0 } ?? Self.location
            let answer = try await answer(at: ".", asking: address)
            print(answer.text, terminator: "")
            Process.Exit.normal(answer.code)
        }
    }

    extension Fleet.Application.Context {
        typealias List = (Fleet.Application.Lint.Setting) -> (_ kinds: [Fleet::Fleet.Source.Kind], _ brief: Swift.Bool) async throws(Fleet::Fleet.Error) -> Swift.String

        func answer(
            at directory: File.Path,
            asking address: Swift.String,
            listing list: List = Fleet.Application.Lint.Setting.rules,
            stated definitions: [Lint.Definition] = Fleet::Fleet.Catalog.stated
        ) async throws(Fleet::Fleet.Error) -> (text: Swift.String, code: Swift.Int32) {
            let part = Part.stated(part)
            let place = try Place(at: directory, paths: paths)
            let graph = Self.graph(of: place)
            let work = try Work(targets: targets, kinds: kinds, place: place, among: graph?.targets.map(\.name) ?? [])
            let checkout = Self.checkout(of: place, work: work)
            var texts: Swift.Result<Swift.String, Fleet::Fleet.Error>?
            var asked: Swift.String?
            if case .one(let id) = part { asked = id }
            if part != .rules {
                do throws(Fleet::Fleet.Error) {
                    let text = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in try Self.asked(address, checkout: checkout) }
                    texts = .success(
                        try Self.markdown(
                            text,
                            repository: checkout.repository,
                            reading: Self.written(work.paths, in: place),
                            asked: asked,
                            command: command(part: "<id>")
                        )
                    )
                } catch {
                    texts = .failure(error)
                }
            }
            var rules: Swift.Result<Listing, Fleet::Fleet.Error>?
            if part == nil || part == .rules {
                do throws(Fleet::Fleet.Error) {
                    rules = .success(try await Self.rules(for: work.kinds, in: place, listing: list))
                } catch {
                    rules = .failure(error)
                }
            }
            return Self.composed(
                head: ([Self.line(of: place), work.line] + Self.stated(by: checkout)).map { $0 + "\n" }.joined(),
                texts: texts,
                waiting: part == nil || part == .texts ? Fleet::Fleet.Catalog.waiting(definitions, for: work.kinds) : [],
                rules: rules,
                bound: part == nil ? Self.bound : .max,
                again: again
            )
        }

        static func graph(of place: Place) -> Package.Manifest.Declaration? {
            guard place.folder != nil, let text = Lint.Rule.Scope.File.text(at: "\(place.root)/Package.swift") else { return nil }
            return Package.Manifest.Declaration(tree: Parser.parse(source: text))
        }

        static func checkout(of place: Place, work: Work) -> Fleet::Fleet.Checkout {
            Fleet::Fleet.Checkout(
                reading: place.top,
                repository: place.repository,
                folder: place.folder.flatMap { $0.isEmpty ? nil : Git.Path(rawValue: $0) },
                targets: work.targets,
                kinds: work.kinds
            )
        }

        static func stated(by checkout: Fleet::Fleet.Checkout) -> [Swift.String] {
            var lines: [Swift.String] = []
            if let leaf = checkout.leaf {
                lines.append(
                    "The manifest says: leaf \(leaf.rawValue)\(checkout.inferred ? ", read from the folder's name" : ""); "
                        + "the package has \(checkout.store ? "a" : "no") store."
                )
            }
            func list(_ names: [Swift.String]) -> Swift.String { names.isEmpty ? "none" : names.joined(separator: ", ") }
            for target in checkout.facts {
                lines.append(
                    "Target \(target.name): own packages \(list(target.own)); reach \(list(target.reach))"
                        + (target.tested.map { "; tests \($0)" } ?? "") + "."
                )
            }
            return lines
        }

        var again: Swift.String { command(part: "rules") }

        func command(part: Swift.String) -> Swift.String {
            let quoted = Fleet.Application.Conformances.quoted
            let words = targets.map { "--target \(quoted($0))" } + kinds.map { "--kind \(quoted($0))" } + paths.map(quoted)
            return (["rule codes context --part \(part)"] + words).joined(separator: " ")
        }

        static func written(_ paths: [Swift.String], in place: Place, git: Git.Client = .init()) -> [Swift.String] {
            paths.flatMap { path -> [Swift.String] in
                guard path == "-" || path.hasSuffix("/-") else { return [path] }
                return files(under: Swift.String(path.dropLast()), in: place, git: git)
            }
            .compactMap { Lint.Rule.Scope.File.text(at: "\(place.root)/\($0)") }
        }

        private static func files(under folder: Swift.String, in place: Place, git: Git.Client) -> [Swift.String] {
            do throws(Git.Client.Error) {
                let untracked = try git.status(at: place.root).filter { $0.index == .untracked }
                    .map { Swift.String(decoding: $0.path, as: Swift.UTF8.self) }
                let prefix = place.folder.map { $0.isEmpty ? "" : $0 + "/" } ?? ""
                let listed = (try git.paths(at: place.top) + untracked).compactMap { path in
                    path.hasPrefix(prefix) ? Swift.String(path.dropFirst(prefix.count)) : nil
                }
                return listed.filter { $0.hasPrefix(folder) && $0.hasSuffix(".swift") }
            } catch {
                return []
            }
        }

        static func line(of place: Place) -> Swift.String {
            guard place.folder == nil else { return "Context of \(place.repository), \(Place.named(place.folder))." }
            let packages = place.packages
            return "Context of \(place.repository), with no package: no Package.swift stands at or above this place in the checkout, so no dependencies are stated. "
                + (packages.isEmpty ? "No folder of the checkout holds one." : "Folders that hold one: \(packages.joined(separator: ", ")).")
        }

        static func composed(
            head: Swift.String,
            texts: Swift.Result<Swift.String, Fleet::Fleet.Error>?,
            waiting: [Swift.String] = [],
            rules: Swift.Result<Listing, Fleet::Fleet.Error>?,
            bound: Swift.Int,
            again: Swift.String
        ) -> (text: Swift.String, code: Swift.Int32) {
            var text = head
            var code: Swift.Int32 = 0
            switch texts {
            case nil: break
            case .success(let markdown): text += "\n\(unchecked)\n\n\(markdown)"

            case .failure(let error):
                text += "\n\(unchecked)\n\n\(error)\n"
                code = 1
            }
            if !waiting.isEmpty { text += "\n" + waiting.joined(separator: "\n") + "\n" }
            switch rules {
            case nil: break

            case .success(let listing):
                let section = "\n\(checked)\n\n\(listing.text)" + (listing.text.hasSuffix("\n") ? "" : "\n")
                if listing.rules == 0 || text.count + section.count <= bound {
                    text += section
                } else {
                    text +=
                        "\n\(checked)\n\nNot printed: \(listing.rules) rules in \(section.count) characters, which with the above is more than "
                        + "the \(bound) characters one answer holds. This prints them:\n\n    \(again)\n"
                }

            case .failure(let error):
                text += "\n\(checked)\n\nThe lint rules could not be listed: \(error)\n"
                code = 1
            }
            return (text, code)
        }

        private static func rules(
            for kinds: [Fleet::Fleet.Source.Kind],
            in place: Place,
            listing list: List
        ) async throws(Fleet::Fleet.Error) -> Listing {
            guard place.folder != nil else {
                return Listing(
                    text: "Lint judges a package, and there is none here. "
                        + (place.packages.isEmpty
                            ? "The checkout holds none."
                            : "Run this command in one of these folders, or give it a path in one: \(place.packages.joined(separator: ", ")).")
                )
            }
            let git = Git.Client()
            let revision: Swift.String
            do throws(Git.Client.Error) {
                revision = try git.head(at: place.top).description
            } catch {
                throw .repository("cannot read the Git checkout at \(place.top): \(error)")
            }
            var notes: [Swift.String] = []
            var inventory: Fleet::Fleet.Inventory?
            var roles = Fleet::Fleet.Roles()
            do throws(Fleet::Fleet.Error) {
                inventory = try await Fleet::Fleet.Inventory.obtain("")
                roles = try await Fleet::Fleet.Roles.obtain("")
            } catch {
                notes.append("Not all of rule.codes' facts about \(place.repository) were read, so rules of its class may be missing: \(error)")
            }
            let setting = try Fleet.Application.Lint.Setting(
                at: place.root,
                origin: place.repository,
                revision: revision,
                inventory: inventory ?? .init(rows: []),
                roles: roles,
                git: git
            )
            if inventory != nil { notes += setting.notes }
            return Listing(listed: try await list(setting)(kinds, true), notes: notes)
        }
    }

    extension Fleet.Application.Context {
        package static func asked(_ address: Swift.String, checkout: Fleet::Fleet.Checkout) throws(Fleet::Fleet.Error) -> Swift.String {
            var output = try Self.fetched(address, query: checkout.query)
            if case .exited(22) = output.status, checkout != checkout.bare {
                output = try Self.fetched(address, query: checkout.bare.query)
            }
            guard case .exited(0) = output.status else {
                let line = output.error.split(separator: "\n").first.map(Swift.String.init) ?? "\(output.status)"
                let said = line.hasPrefix("curl: ") ? Swift.String(line.dropFirst("curl: ".count)) : line
                throw .process("no guidance was received: \(address) did not answer: \(said)")
            }
            return output.output
        }

        private static func fetched(_ address: Swift.String, query: Swift.String) throws(Fleet::Fleet.Error) -> Process.Output {
            let location = address + (address.contains("?") ? "&" : "?") + query
            let output: Process.Output
            do throws(Process.Error) {
                output = try Process.Spawn.run(
                    .init(
                        executable: "curl",
                        arguments: ["--silent", "--show-error", "--fail", "--location", "--max-time", "60", location],
                        stdout: .pipe,
                        stderr: .pipe
                    )
                )
            } catch {
                throw .process("no guidance was received: cannot run curl to ask \(address): \(error)")
            }
            return output
        }

        package static func markdown(
            _ text: Swift.String,
            repository: Fleet::Fleet.Repository.Slug,
            reading texts: [Swift.String] = [],
            asked: Swift.String? = nil,
            command: Swift.String = "rule codes context --part <id>"
        ) throws(Fleet::Fleet.Error) -> Swift.String {
            let answer = try Fleet::Fleet.Checkout.Answer(text)
            var facts: [Swift.String] = []
            for part in answer.parts {
                for fact in part.facts where !facts.contains(fact) { facts.append(fact) }
            }
            var lines: [Swift.String] = [
                "Guidance of release \(answer.release ?? "unnamed") for \(repository).",
                facts.isEmpty ? "Facts that fit: none." : "Facts that fit: \(facts.joined(separator: ", ")).",
            ]
            let shown: [Fleet::Fleet.Checkout.Answer.Part]
            if let asked {
                shown = answer.parts.filter { $0.id == asked }
                guard !shown.isEmpty else {
                    let ids = answer.parts.map(\.id).joined(separator: ", ")
                    throw .configuration("--part \(asked) is no part of the context; it is texts, rules or one of \(ids)")
                }
            } else {
                shown = Fleet::Fleet.Checkout.Answer.Part.brought(answer.parts, by: texts)
            }
            let named = Fleet::Fleet.Checkout.Answer.Part.additions(to: shown, from: answer.named)
            for (part, additions) in zip(shown, named) {
                lines += [
                    "",
                    "## \(part.id)",
                    "",
                    part.facts.isEmpty
                        ? "Fits: always."
                        : "Fits because: \(part.facts.joined(separator: ", ")).",
                    "",
                    Self.trimmed(part.text),
                ]
                if !additions.isEmpty {
                    lines += ["", "Named above:", ""] + additions.map { "- " + Self.trimmed($0.text) }
                }
            }
            guard asked == nil else { return lines.joined(separator: "\n") + "\n" }
            let printed = Swift.Set(shown.map(\.id))
            let rest = answer.parts.filter { !printed.contains($0.id) }
            if !rest.isEmpty {
                lines += [
                    "",
                    "## Not printed",
                    "",
                    "In scope and not at home; a write whose text holds one of a part's words brings it. This prints one:",
                    "",
                    "    \(command)",
                    "",
                ]
                lines += rest.map { part in
                    part.words.isEmpty ? "- \(part.id)" : "- \(part.id): \(part.words.map { "`\($0)`" }.joined(separator: ", "))"
                }
            }
            lines += ["", "## Not sent", ""]
            lines.append(
                answer.past == .zero
                    ? "None: every part that fits was sent."
                    : "\(answer.past) parts that fit: past the bound of bytes of one answer."
            )
            let unjudged = answer.unjudged.map(Self.unjudged)
            if !unjudged.isEmpty {
                lines += [
                    "",
                    "## Not judged",
                    "",
                    "The public census states no class for \(repository), so these parts may fit and were not sent: "
                        + "\(unjudged.joined(separator: ", ")). Ask the signed-in rule.codes tool guidance with the same facts.",
                ]
            }
            return lines.joined(separator: "\n") + "\n"
        }

        private static func trimmed(_ text: Swift.String) -> Swift.String {
            var rest = text[...]
            while rest.last?.isNewline == true { rest = rest.dropLast() }
            return Swift.String(rest)
        }

        private static func unjudged(_ part: Fleet::Fleet.Checkout.Answer.Unjudged) -> Swift.String {
            part.classes.isEmpty ? part.id : "\(part.id) (fits a repository of class \(part.classes.joined(separator: " or ")))"
        }
    }
#endif
