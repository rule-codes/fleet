#if Command
    package import Command
    import Compiler
    import Compiler_Symbol_Graph
    import Console
    import File_System
    import Git
    import JSON
    import Path
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_CI_Validation
    import Fleet_Counted
    import Fleet_Laws
    import Fleet_Readme
    import Fleet_Standard
    import Fleet_Sweep
    import Version

    extension Fleet.Application {
        @Memberwise
        package struct Readme: Sendable, Command::Command.`Protocol` {
            package var repository: Swift.String = ""
            package var inventory: Swift.String = ""
            package var interface: Swift.String = ""
            package var offer: Swift.String = ""
            package var original: Swift.String = ""
            package var catalogue: Swift.String = ""
            package var released: Swift.String = ""
            package var ready: Swift.String = ""
            package var local: Swift.Bool = false
            package var check: Swift.Bool = false
            package var write: Swift.Bool = false
            package var json: Swift.Bool = false
        }
    }

    extension Fleet.Application.Readme {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "readme",
                abstract: "Print or write the package's generated README, or check README.md against it.",
                discussion: """
                    No session writes or commits a README that the sweep writes: that of a public, unarchived repository of \
                    \(Fleet.organization), \(Fleet.interfaces), \(Fleet.products) or \(Fleet.forks). There `rule codes sweep readmes` writes it, the first \
                    one included, and a release makes the README of its tag itself; `rule codes lint --changed` refuses a \
                    changed one. --write is for a person, and for a private repository, which the sweep does not cover. \
                    Run it in a package directory. --repository must be the repository that the checkout's origin names, \
                    where it has one (a clone of a local clone is followed to the address behind it), or the command stops \
                    and names both. The README holds the repository's description and class from \
                    rule.codes' inventory, the licence, the install lines of its library products, \
                    the products, traits and platforms of Package.swift, the types and \
                    protocols of the public interface rule.codes records for the repository, the operations of each \
                    @Interface its targets declare (by name, and by HTTP method and path where the operation has a \
                    route), and the law functions \
                    of its Test Support targets, in the directories Package.swift gives them: their package functions \
                    whose result names Violation, and the package static functions returning Bool in a type named \
                    Laws. The Laws section lists the law functions only, and a package with none has no Laws \
                    section. --write writes the generated README to README.md, \
                    which it reads first; a shell redirect to README.md empties the file before it can be read, \
                    so a section of it that has no source elsewhere would be lost. A README.md that holds other text the \
                    generator does not write (a section, a paragraph or a remark on an item) is left as it is, save the lines the generator owns: --write \
                    renews the licence line where it is one the generator wrote, adds below the title the line that the package is not affiliated \
                    with the one it is named for where the first ten lines do not say so, then stops and names that text, and --check names it as README-HANDWRITTEN beside README-GENERATED. The README \
                    of a repository of \(Fleet.forks) is made otherwise, of the title, an opening that says whose work the original is, \
                    which version the fork matches and which licence covers what, and the section `\(Fleet::Fleet.Readme.Fork.Page.licence)`. \
                    These come from the inventory, from what GitHub records of the original, from the licence files at the root of the \
                    checkout and from the published offer. The items under `\(Fleet::Fleet.Readme.Fork.Page.differs)…` are the accepted differences that the \
                    inventory states under excludes with a kind: an item it does not state goes, one that is missing is added after the last, and the \
                    text around the items stays. All else in it is a person's and stays word for word in its order; what a \
                    person wrote in the licence section moves to `## Notice`. Where no line of it gives the fork's address to a manifest, \
                    the generator adds `\(Fleet::Fleet.Readme.Fork.Page.swap)`. A fork whose licence files hold no AGPL text has only the \
                    original's code: the opening says that it is not finished, and the README it had follows whole under \
                    `\(Fleet::Fleet.Readme.Fork.Page.original)`. An original whose address leads to the fork was transferred, and is \
                    named as maintained there. A repository of \(Fleet.forks) without an original in the inventory has nothing to judge \
                    (state empty). In every other README `## Start` stays word for word. It stands under the install lines: it is \
                    the package's own words on how a newcomer begins, such as a first file and the command that runs it. \
                    `## Left out` and `## Notice` stand at the end of the generated README, `## Left out` first. `## Left out` \
                    lists what the package leaves out of what it implements, with the reason: written from \
                    what the inventory states under excludes with the signed-in tool census_state. `## Notice` points to \(Fleet::Fleet.Readme.notices) at the \
                    package's root, which holds the notices of third-party material in full. Where a package has no such \
                    source for one of the two, the section of README.md stays word for word, and where README.md has it no \
                    more, the section of the newest commit of README.md that held it comes back; a package that never had \
                    one gets none. A repository \
                    with no interface record gets no Interface section. A module that no library product \
                    names, of a target whose Swift files mostly stand in a folder named Generated, is not listed: under its \
                    name stands the count of its declarations. --local makes the \
                    interface record from the checkout instead, for a repository whose interface rule.codes does not record, \
                    such as a private one: from the symbol graphs `swift package \
                    dump-symbol-graph` writes, as census records them: per module, the symbols that the files of its own \
                    target declare, test support targets included; \
                    the description and class come from the inventory all the same. The public inventory holds no private \
                    repository: for one, save what the signed-in tool census_placement answers for it in a file outside the \
                    checkout, and give that file with --inventory. Above the install lines, one sentence says which public test \
                    programs and public test data cover the package, or that only its own tests do: every standard has it, and \
                    any other package whose Tests or workflows name one that the generator knows. The licence line stands above the install lines, in the \
                    README of every repository that is not private: AGPL 3.0 only, or the commercial licence with its \
                    lowest yearly price and the link to https://rule.codes/licence. The price is the lowest yearly \
                    figure of the published offer, https://rule.codes/licence.json, or of the local copy --offer \
                    names; with --local and no --offer the line names no price. A repository whose inventory statement \
                    names a vendor (vendor) is a vendor interface: its README starts by saying that it is unofficial \
                    and not affiliated with or endorsed by the vendor. The README of a standard, by its class in the \
                    inventory, starts by saying that it is an independent implementation, not affiliated with, endorsed \
                    by or certified by the body whose document it is, or not affiliated with or endorsed by the company; \
                    one whose publisher is neither gets no such line. Where the statement names well-known Swift packages that share a \
                    module or a package name with this one (clash), the README says under the install lines what a user \
                    who wants both writes, and it says so too for a module clash of any package beneath this one, by \
                    census's catalogue (--catalogue names a local copy; with --inventory and without it, and with \
                    --local, nothing beneath is read). The field holds `owner/repo Module Alias [Product]` entries separated by \
                    `;`: `-` for Module where only the package name is shared, and for Alias the new name of their \
                    module, `ours:Name` for the new name of ours, or `-` where no alias is known to work. Where the statement answers the later documents that replaced or \
                    changed the one the package implements (later), the section `## Later documents` has one line for \
                    each: `- Follows RFC 9557: ` or `- Does not follow RFC 9846: `, then the reason. The answer is \
                    stated with the signed-in tool census_state, never written in README.md. --check prints \
                    README-GENERATED when README.md is not the generated text, README-INDEPENDENCE when its first ten lines do not say what the \
                    generated affiliation line says, README-INTERFACE-STALE in its place when \
                    Sources or Package.swift changed since the commit of rule.codes' interface record (without --check \
                    the command then stops and writes nothing), and README-START, README-LEFT-OUT or \
                    README-NOTICE when README.md has no `## Start`, `## Left out` or `## Notice` section but an earlier \
                    commit of it had one. The install line names the package's newest version, as census's public record of \
                    releases holds it (--ready names a local copy; with --inventory and without it, and with --local, \
                    none is read), and main where the record holds none. In the commit a tag points at it names that \
                    tag's version, as --released writes and checks it. A repository the public inventory has no entry for, such as a private \
                    one, is named on the standard error, for its README then lacks the lines the inventory gives. --check --json prints instead one JSON \
                    object, as coverage and conformances print theirs: package, state (green or red), the count of \
                    each finding under its code, and the counts of law functions and law bullets. The exit status is 0 when it printed the README or \
                    found nothing, 1 when it found something, and 2 when it could not run.

                    The family of a README says which checks `rule codes ci -- package validate` holds it to. It is stated \
                    per repository in rule.codes' inventory, as the field readme of the signed-in tool census_state; where \
                    none is stated, a repository whose Package.swift offers a product is held to E, and any other \
                    gets the finding README-family-unset. The families:

                    """ + Fleet.CI.Validation.Readme.Family.help
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.repository,
                    name: .long(.literal("repository")),
                    placeholder: "owner/name",
                    help: .init(abstract: "The repository the package is, as rule.codes names it.")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "path",
                    help: .init(abstract: Fleet.Inventory.help)
                )
                Command::Command.Option(
                    \.interface,
                    name: .long(.literal("interface")),
                    placeholder: "path",
                    help: .init(abstract: "A local copy of the interface record, as rule.codes serves it or census interface writes it (default: fetched from rule.codes).")
                )
                Command::Command.Option(
                    \.catalogue,
                    name: .long(.literal("catalogue")),
                    placeholder: "path",
                    help: .init(abstract: "A local copy of census's catalogue of packages (default: fetched from rule.codes).")
                )
                Command::Command.Option(
                    \.ready,
                    name: .long(.literal("ready")),
                    placeholder: "path",
                    help: .init(abstract: "A local copy of census's readiness, which records each package's releases (default: fetched from rule.codes).")
                )
                Command::Command.Option(
                    \.offer,
                    name: .long(.literal("offer")),
                    placeholder: "path",
                    help: .init(abstract: "A local copy of the published offer (default: fetched from rule.codes).")
                )
                Command::Command.Option(
                    \.original,
                    name: .long(.literal("original")),
                    placeholder: "path",
                    help: .init(abstract: "For a fork: a local copy of what GitHub's API records of the original (default: asked of GitHub).")
                )
                Command::Command.Option(
                    \.released,
                    name: .long(.literal("released")),
                    placeholder: "version",
                    help: .init(abstract: "Make the README a release gets, whose install line names this version, such as 0.1.0 (default: the newest recorded).")
                )
                Command::Command.Flag(
                    \.local,
                    name: .long(.literal("local")),
                    help: .init(
                        abstract: "Make the interface record from a local build, for a repository whose interface rule.codes does not record."
                    )
                )
                Command::Command.Flag(
                    \.check,
                    name: .long(.literal("check")),
                    help: .init(abstract: "Check README.md against the generated README.")
                )
                Command::Command.Flag(
                    \.write,
                    name: .long(.literal("write")),
                    help: .init(abstract: "Write README.md, for a person or a private repository only: where the sweep writes a README, no session writes or commits it.")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "With --check, print one JSON object with the counted findings.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try await outcome()
            } catch {
                Console.Output.error("rule codes readme: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func outcome() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            guard let slug = Fleet.Repository.Slug(repository) else { throw .configuration("give --repository owner/name") }
            if write, check { throw .configuration("give --write or --check, not both") }
            if local, !self.interface.isEmpty { throw .configuration("give --local or --interface, not both") }
            try await Self.confirm(slug, isRepositoryOf: ".")
            if slug.owner.description == Fleet.forks { return try await fork(slug) }
            let package = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("Package.swift"))
            let manifest = Fleet::Fleet.Readme.Manifest(package)
            let named = released.isEmpty ? nil : try Fleet.Application.Tag.Release.version(released)
            let row: Fleet::Fleet.Inventory.Row?
            let interface: Fleet::Fleet.Readme.Interface?
            var carried: [Fleet::Fleet.Readme.Clash] = []
            let terms = try await terms()
            let path = try Fleet.Application.Compose.path("README.md")
            let existing = File(path).stat.isFile ? try Fleet.Application.Rename.text(at: path) : nil
            if local {
                row = try await Fleet.Inventory.obtain(inventory)[repository]
                guard row != nil else { throw .configuration(Self.unlisted(slug, in: inventory)) }
                interface = try await Self.built()
            } else {
                let rows = try await Fleet.Inventory.obtain(inventory)
                row = rows[repository]
                if row == nil { Console.Output.error("rule codes readme: \(Self.unlisted(slug))\n") }
                if write, let existing, row?.visibility != "private", !Fleet::Fleet.Readme.handwritten(in: existing).isEmpty {
                    var renewed = terms.map { Fleet::Fleet.Readme.renewed(existing, offer: $0) } ?? existing
                    if let line = Fleet::Fleet.Readme.independence(of: slug, row: row, manifest: manifest) {
                        renewed = Fleet::Fleet.Readme.placed(independence: line, in: renewed)
                    }
                    if renewed != existing { try Fleet.Application.Rename.write(renewed, to: path) }
                }
                if inventory.isEmpty || !catalogue.isEmpty {
                    let takes = try Self.takes(
                        try await Fleet.Inventory.text(catalogue, from: Fleet.Inventory.catalogue, as: "census's catalogue", option: "--catalogue")
                    )
                    carried = try Fleet::Fleet.Readme.Clash.carried(by: slug, takes: takes) { rows[$0]?.clash }
                }
                let record = try await Self.record(of: slug, at: self.interface)
                interface = try record.map { text throws(Fleet::Fleet.Error) in try Fleet::Fleet.Readme.Interface(json: text) }
            }
            let version = if let named { named } else { try await newest(of: slug) }
            let stale = local ? nil : try await Self.stale(interface)
            if let stale, !check {
                throw .configuration(
                    "the interface record is of \(stale), and Sources or Package.swift changed since; wait for the next sweep"
                )
            }
            let laws = Fleet::Fleet.Laws(supports: try Fleet.Application.Laws.sources(under: manifest.supports))
            var declarations: [Swift.String] = []
            var counted: Swift.Set<Swift.String> = []
            for directory in manifest.sources {
                let files = try Fleet.Application.Allocations.swiftFiles(under: directory)
                if let folder = Git::Git.Path(rawValue: directory), let module = manifest.counted(folder, files: files) { counted.insert(module) }
                for file in files {
                    declarations.append(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file)))
                }
            }
            let standard = Fleet::Fleet.Readme.omitting(excludes: row?.excludes ?? [], of: slug)
            let noticed = File(try Fleet.Application.Compose.path(Fleet::Fleet.Readme.notices)).stat.isFile
            var recovered: [Swift.String] = []
            for kept in Fleet::Fleet.Readme.lacking(in: existing, standard: standard, noticed: noticed) {
                if let section = try await Self.earlier(kept) { recovered.append(section) }
            }
            let earlier = recovered.isEmpty ? nil : recovered.joined(separator: "\n\n")
            let generated = Fleet::Fleet.Readme.render(
                repository: slug,
                row: row,
                manifest: manifest,
                interface: interface,
                counted: counted,
                contracts: Fleet::Fleet.Readme.contracts(in: declarations),
                offer: terms,
                laws: laws,
                clashes: try Fleet::Fleet.Readme.Clash.stated(row?.clash, of: slug),
                carried: carried,
                standard: standard,
                suites: try Self.suites(),
                existing: existing,
                earlier: earlier,
                noticed: noticed,
                released: version
            )
            if write {
                let handwritten = Fleet::Fleet.Readme.handwritten(in: existing)
                guard existing == generated || handwritten.isEmpty else {
                    throw .configuration(Fleet::Fleet.Readme.Finding.handwritten(handwritten).message)
                }
                if existing != generated { try Fleet.Application.Rename.write(generated, to: path) }
                return 0
            }
            guard check else {
                print(generated, terminator: "")
                return 0
            }
            let findings = Fleet::Fleet.Readme.findings(existing: existing, generated: generated, earlier: earlier, stale: stale != nil)
            return report(findings, laws: laws.names.count, bullets: Fleet::Fleet.Readme.bullets(in: existing ?? "").count)
        }

        static func confirm(_ repository: Fleet::Fleet.Repository.Slug, isRepositoryOf checkout: Swift.String) async throws(Fleet::Fleet.Error) {
            guard let address = try await Fleet.Application.origin(of: checkout),
                let origin = Fleet::Fleet.Repository.Slug(remote: address)
            else { return }
            guard origin.description.lowercased() == repository.description.lowercased() else {
                throw .configuration(
                    "--repository names \(repository), and the origin of this checkout is \(origin); "
                        + "give --repository \(origin), or set origin to the repository's present address"
                )
            }
        }

        static func suites(in root: Swift.String = ".") throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Readme.Suite] {
            var texts: [Swift.String] = []
            for directory in ["Tests", ".github/workflows"] where File(try Fleet.Application.Compose.path("\(root)/\(directory)")).stat.isDirectory {
                let base = "\(try Fleet.Application.Compose.path("\(root)/\(directory)"))"
                for file in try Fleet.Application.Allocations.files(under: "\(root)/\(directory)", where: { _ in true }) {
                    texts.append(Swift.String(file.dropFirst(base.count)))
                    if directory != "Tests" { texts.append(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))) }
                }
            }
            return Fleet::Fleet.Readme.Suite.found(in: texts)
        }

        private func newest(of repository: Fleet::Fleet.Repository.Slug) async throws(Fleet::Fleet.Error) -> Version.Semantic? {
            guard !ready.isEmpty || (inventory.isEmpty && !local) else { return nil }
            let record = try await Fleet.Inventory.text(ready, from: Fleet.Application.Tag.Readiness.location, as: "census's readiness", option: "--ready")
            return try Self.newest(of: repository, in: record)
        }

        static func newest(of repository: Fleet::Fleet.Repository.Slug, in record: Swift.String) throws(Fleet::Fleet.Error) -> Version.Semantic? {
            _ = try Fleet.Application.Tag.Readiness(record)
            return Fleet::Fleet.Sweep.Tag.held(in: record)[repository.description.lowercased()]?.version
        }

        func report(_ findings: [Fleet::Fleet.Readme.Finding], laws: Swift.Int = 0, bullets: Swift.Int = 0) -> Swift.Int32 {
            if json {
                func count(_ code: Swift.String) -> JSON { .number(findings.count { $0.code == code }) }
                let handwritten = findings.compactMap { finding -> Swift.String? in
                    switch finding {
                    case .foreign(let lines), .handwritten(let lines): Fleet::Fleet.Readme.Finding.shown(lines)
                    case .differs, .interfaceStale, .lost, .unstated: nil
                    }
                }
                print(
                    JSON.object([
                        ("package", .string(repository)),
                        ("state", .string(findings.isEmpty ? "green" : "red")),
                        ("README-GENERATED", count("README-GENERATED")),
                        ("README-INTERFACE-STALE", count("README-INTERFACE-STALE")),
                        ("README-NOTICE", count("README-NOTICE")),
                        ("README-START", count("README-START")),
                        ("README-LEFT-OUT", count("README-LEFT-OUT")),
                        ("README-HANDWRITTEN", count("README-HANDWRITTEN")),
                        ("README-INDEPENDENCE", count("README-INDEPENDENCE")),
                        ("handwritten", handwritten.first.map(JSON.string) ?? .null),
                        ("law functions", .number(laws)),
                        ("law bullets", .number(bullets)),
                    ]).serialize()
                )
            } else {
                for finding in findings { print("\(repository)\t\(finding.code)\t\(finding.message)") }
            }
            return findings.isEmpty ? 0 : 1
        }

        static func unlisted(_ repository: Fleet::Fleet.Repository.Slug) -> Swift.String {
            "the public inventory has no entry for \(repository), as for every private repository, so the README has no description, vendor or class line; "
                + "--inventory gives the inventory to read instead"
        }

        static func unlisted(_ repository: Fleet::Fleet.Repository.Slug, in inventory: Swift.String) -> Swift.String {
            (inventory.isEmpty ? "the public inventory has no entry for \(repository), as for every private repository" : "\(inventory) has no entry for \(repository)")
                + "; save what the signed-in tool census_placement answers for it in a file outside the checkout, and give that file with --inventory. "
                + "A repository that is not there either is first stated with census_state"
        }

        func terms() async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Readme.Offer? {
            let published: Swift.String? =
                if !offer.isEmpty {
                    try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(offer))
                } else if local {
                    nil
                } else {
                    try await Self.fetched(Fleet::Fleet.Readme.Offer.location, what: "the published offer")
                }
            if !local, published == nil { throw .process("\(Fleet::Fleet.Readme.Offer.location) answers 404") }
            return try published.map { text throws(Fleet::Fleet.Error) in try Fleet::Fleet.Readme.Offer(json: text) }
        }

        static func takes(_ text: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String: [Swift.String]] {
            let document: JSON
            do throws(JSON.Error) {
                document = try JSON.parse(text)
            } catch {
                throw .configuration("census's catalogue is not JSON: \(error)")
            }
            guard let entries = document["entries"].array else { throw .configuration("census's catalogue holds no entries array") }
            var takes: [Swift.String: [Swift.String]] = [:]
            for entry in entries {
                guard let repository = Swift.String(entry["repository"] as JSON?) else { continue }
                takes[repository] = (entry["takes"].array ?? []).compactMap { Swift.String($0 as JSON?) }
            }
            return takes
        }

        private static func earlier(_ kept: Fleet::Fleet.Readme.Kept) async throws(Fleet::Fleet.Error) -> Swift.String? {
            let log = try await git(["log", "--format=%H", "-S", kept.rawValue, "--", "README.md"])
            guard let commit = log?.split(separator: "\n").first else { return nil }
            let text = try await git(["show", "\(commit):README.md"])
            return if let section = kept.section(in: text) { section } else { kept.section(in: try await git(["show", "\(commit)^:README.md"])) }
        }

        static func stale(_ interface: Fleet::Fleet.Readme.Interface?, in folder: Swift.String = ".") async throws(Fleet::Fleet.Error) -> Swift.String? {
            guard let sha = interface?.sha?.description else { return nil }
            let commit = "\(sha)^{commit}"
            if try await git(["-C", folder, "cat-file", "-e", commit]) == nil {
                _ = try await git(["-C", folder, "fetch", "--quiet", "origin", sha])
                guard try await git(["-C", folder, "cat-file", "-e", commit]) != nil else {
                    throw .process("the interface record is of \(sha), a commit this checkout and its origin do not have")
                }
            }
            guard let changed = try await git(["-C", folder, "diff", "--name-only", sha, "HEAD", "--", "Sources", "Package.swift"]) else {
                throw .process("git cannot compare \(sha) with HEAD")
            }
            return changed.isEmpty ? nil : sha
        }

        private static func git(_ arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String? {
            let ran = try await Fleet.Application.Sweep.Lint.run(["git"] + arguments)
            return ran.code == 0 ? ran.out : nil
        }

        private static func built() async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Readme.Interface {
            let root = "\(try Fleet.Application.Rename.resolved("."))"
            let described = try await Fleet.Application.Sweep.Lint.run(["swift", "package", "--scratch-path", ".build", "describe", "--type", "json"])
            guard described.code == 0 else { throw .process("swift package describe failed: \(described.err.suffix(800))") }
            let directories = try directories(described: described.out, in: root)
            var modules: [Swift.String: [Fleet::Fleet.Readme.Interface.Symbol]] = [:]
            for graph in try await Fleet.Application.Unused.graphs(build: ".build") {
                guard let directory = directories[graph.module] else { continue }
                for symbol in graph.declared(in: directory) {
                    modules[graph.module, default: []].append(.init(kind: symbol.kind, name: symbol.name))
                }
            }
            return Fleet::Fleet.Readme.Interface(
                sha: nil,
                modules: modules.sorted { $0.key < $1.key }.map { .init(name: $0.key, symbols: $0.value) }
            )
        }

        private static func directories(described: Swift.String, in root: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String: Path::Path] {
            let package: JSON
            do throws(JSON.Error) {
                package = try JSON.parse(described)
            } catch {
                throw .process("cannot read what swift package describe printed: \(error)")
            }
            var directories: [Swift.String: Path::Path] = [:]
            for target in [package["targets"].array].compactMap(\.self).joined() {
                directories[Swift.String(target["c99name"])] = try Fleet.Application.Compose.path("\(root)/\(Swift.String(target["path"]))")
            }
            return directories
        }

        private static func record(of repository: Fleet::Fleet.Repository.Slug, at path: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String? {
            guard path.isEmpty else { return try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(path)) }
            return try await fetched(Fleet::Fleet.Readme.Interface.location(of: repository), what: "the interface record")
        }

        static func fetched(_ location: Swift.String, what: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String? {
            try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) -> Swift.String? in
                let output: Process.Output
                do throws(Process.Error) {
                    output = try Process.Spawn.run(
                        .init(
                            executable: "curl",
                            arguments: ["--silent", "--show-error", "--location", "--max-time", "60", "--write-out", "\n%{http_code}", location],
                            stdout: .pipe,
                            stderr: .pipe
                        )
                    )
                } catch {
                    throw .process("cannot run curl to fetch \(what): \(error)")
                }
                let text = output.output
                guard case .exited(0) = output.status, let newline = text.lastIndex(of: "\n") else {
                    throw .process("cannot fetch \(location): curl ended \(output.status)")
                }
                let status = text[newline...].dropFirst()
                if status == "404" { return nil }
                guard status == "200" else { throw .process("cannot fetch \(location): HTTP \(status)") }
                return Swift.String(text[..<newline])
            }
        }
    }
#endif
