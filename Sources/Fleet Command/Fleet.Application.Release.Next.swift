#if Command
    import Async_Fanout
    package import Command
    import File_System
    import JSON
    import Package
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Readme
    import Fleet_Sweep
    import Sweep
    import Version

    extension Fleet.Application.Release {
        @Memberwise
        package struct Next: Sendable, Command::Command.`Protocol` {
            package var broken: [Swift.String] = []
            package var changed: [Swift.String] = []
            package var version: Swift.String = "0.1.0"
            package var list: Swift.String = ""
            package var catalogue: Swift.String = ""
            package var ready: Swift.String = ""
            package var interfaces: Swift.String = ""
            package var into: Swift.String = "release"
            package var site: Swift.String = "https://github.com"
        }
    }

    extension Fleet.Application.Release.Next {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "next",
                abstract: "Say which packages need a new version, which version, and why.",
                discussion: """
                    A package that changed what others can use (its public interface, its products, its traits, its lowest platform or \
                    its tools version) in a way that breaks them gets the next middle number, one that changed in any other way the next last \
                    number, and one whose content is that of its tag gets none. A package that takes a broken one gets the \
                    next middle number when it re-exports it or its own public interface shows a type of it, and the next \
                    last number when not, for its manifest must name the new version; and so on upward from there. From \
                    1.0.0 a break takes the next first number. One that takes several of them moves once. \
                    What changed is census's comparison of each head with its tag (readiness, changes) and the products and traits \
                    of the two manifests. What a public interface shows is read from census's interface records and the imports of the \
                    sources at the record's commit, and what a package takes from its manifest there, what a trait or a condition holds back included: a type can only show where its module is imported publicly. What cannot be decided is \
                    named with the reason, never guessed. --break and --change ask what would move if the packages they \
                    name broke, or changed without a break, and everything else stayed as it is, each package at --version or at its \
                    version in --list. The command changes nothing. The exit status is 0 when every answer was decided, 1 \
                    when one was not, 2 when the command could not do its work.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option<Self, Swift.String>.Many(
                    \.broken,
                    name: .long(.literal("break")),
                    placeholder: "package",
                    help: .init(abstract: "Take this package as broken. Repeat it.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.changed,
                    name: .long(.literal("change")),
                    placeholder: "package",
                    help: .init(abstract: "Take this package as changed without a break. Repeat it.")
                )
                Command::Command.Option(
                    \.version,
                    name: .long(.literal("version")),
                    placeholder: "version",
                    help: .init(abstract: "The version every package has, with --break or --change (default: 0.1.0).")
                )
                Command::Command.Option(
                    \.list,
                    name: .long(.literal("list")),
                    placeholder: "file",
                    help: .init(abstract: "The list of a release, with --break or --change: only its packages, at its versions.")
                )
                Command::Command.Option(
                    \.catalogue,
                    name: .long(.literal("catalogue")),
                    placeholder: "file",
                    help: .init(abstract: "A local copy of census's catalogue (default: fetched from rule.codes).")
                )
                Command::Command.Option(\.ready, name: .long(.literal("ready")), placeholder: "file", help: .init(abstract: "A local copy of census's readiness (default: fetched from rule.codes)."))
                Command::Command.Option(
                    \.interfaces,
                    name: .long(.literal("interfaces")),
                    placeholder: "directory",
                    help: .init(abstract: "Local copies of the interface records, as <owner>/<name>/interface.json (default: fetched from rule.codes).")
                )
                Command::Command.Option(\.into, name: .long(.literal("into")), placeholder: "directory", help: .init(abstract: "The directory the checkouts go into (default: release)."))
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
            await Fleet.Application.Release.ended("next") { () async throws(Fleet::Fleet.Error) in
                let answers = try await command.answers()
                for answer in answers { if let line = answer.line { print(line) } }
                func count(_ step: Fleet.Application.Release.Answer.Step) -> Swift.Int { answers.count { $0.step == step } }
                print("middle \(count(.middle)), last \(count(.last)), undecided \(count(.unread)), unchanged \(count(.stays))")
                return count(.unread) == 0
            }
        }

        func answers(of release: Fleet.Application.Release.Listed? = nil) async throws(Fleet::Fleet.Error) -> [Fleet.Application.Release.Answer] {
            let root = try Fleet.Application.Tag.root(into)
            let names: [Swift.String]
            if let release {
                names = release.tags.keys.sorted()
            } else {
                let taken = try Fleet.Application.Readme.takes(
                    try await Fleet.Inventory.text(catalogue, from: Fleet.Inventory.catalogue, as: "census's catalogue", option: "--catalogue")
                )
                names = taken.keys.map { $0.lowercased() }.sorted()
            }
            let readiness = try await Fleet.Inventory.text(ready, from: Fleet.Application.Tag.Readiness.location, as: "census's readiness", option: "--ready")
            let rows = try Self.rows(readiness)
            let records = try await records(of: names)
            let fleet = "\(root)/sources"
            var heads: [Swift.String: Swift.String] = [:]
            for name in names {
                if let head = records[name]?.head ?? rows[name].flatMap({ Swift.String($0["head"] as JSON?) }) {
                    heads[name] = head
                } else {
                    let listed = try await Fleet.Application.Release.Derived.git(["ls-remote", "\(site)/\(name)", "refs/heads/main"])
                    guard let main = listed.split(separator: "\t").first else { throw .repository("\(name) has no main, and census knows no head of it") }
                    heads[name] = Swift.String(main)
                }
            }
            let takes = try await takes(at: heads, in: fleet)
            let packages =
                broken.isEmpty && changed.isEmpty
                ? try await released(rows, takes: takes, in: fleet, tags: release?.tags ?? Fleet::Fleet.Sweep.Tag.held(in: readiness), listed: release?.versions ?? [:])
                : try supposed(takes: takes)
            var moved = Swift.Set(packages.filter { $0.change != .none }.map(\.name))
            var next = Swift.Array(moved)
            while let name = next.popLast() {
                for package in packages where package.takes.contains(name) && moved.insert(package.name).inserted { next.append(package.name) }
            }
            let (modules, imports) = try await sources(at: heads.filter { moved.contains($0.key) }, in: fleet)
            let shown = Fleet.Application.Release.Shown(records: records, modules: modules, imports: imports, takes: takes)
            return try Fleet.Application.Release.Answer.answers(for: packages) { shown.relation(of: $0, to: $1) }
        }

        private func supposed(takes: [Swift.String: Swift.Set<Swift.String>]) throws(Fleet::Fleet.Error) -> [Fleet.Application.Release.Candidate] {
            let version = try Fleet.Application.Tag.Release.version(version)
            var versions = takes.mapValues { _ in version }
            if !list.isEmpty {
                versions = [:]
                for entry in try Fleet.Application.Release.list(at: list).repositories { versions["\(entry.owner)/\(entry.repository)".lowercased()] = entry.version }
            }
            let broken = Swift.Set(broken.map(Self.name))
            let changed = Swift.Set(changed.map(Self.name))
            for name in broken.union(changed) where versions[name] == nil { throw .configuration("there is no package \(name)") }
            return versions.map { name, version in
                let change: Fleet.Application.Release.Change = broken.contains(name) ? .breaking("it breaks") : changed.contains(name) ? .other("it changed") : .none
                return .init(name: name, version: version, takes: (takes[name] ?? []).filter { versions[$0] != nil }, change: change)
            }
        }

        private func released(
            _ rows: [Swift.String: JSON],
            takes: [Swift.String: Swift.Set<Swift.String>],
            in fleet: Swift.String,
            tags: [Swift.String: Fleet::Fleet.Sweep.Tag],
            listed: [Swift.String: Version.Semantic]
        ) async throws(Fleet::Fleet.Error) -> [Fleet.Application.Release.Candidate] {
            var packages: [Fleet.Application.Release.Candidate] = []
            for (name, tag) in tags.sorted(by: { $0.key < $1.key }) {
                guard let version = tag.version, let row = rows[name], let head = Swift.String(row["head"] as JSON?) else { continue }
                let root = try await fetch(name, at: head, in: fleet)
                var change = try await change(of: name, in: root, since: tag, by: row["changes"].array)
                if let next = listed[name], Sweep::Sweep.Release.breaks(version, in: next) {
                    change = .breaking("the list releases it as \(next), which breaks \(version)")
                }
                packages.append(.init(name: name, version: version, takes: (takes[name] ?? []).filter { tags[$0] != nil }, change: change))
            }
            return packages
        }

        private func change(
            of name: Swift.String,
            in root: Swift.String,
            since tag: Fleet::Fleet.Sweep.Tag,
            by changes: [JSON]?
        ) async throws(Fleet::Fleet.Error) -> Fleet.Application.Release.Change {
            _ = try await Fleet.Application.Release.Derived.git(["-C", root, "fetch", "--quiet", "--depth", "2", "\(site)/\(name)", "refs/tags/\(tag.name)"])
            let parent = try await Fleet.Application.Release.Derived.git(["-C", root, "rev-parse", "FETCH_HEAD^"])
            let differing = try await Fleet.Application.Release.Derived.git(["-C", root, "diff", "--name-only", parent, "HEAD"])
            if differing.isEmpty { return .none }
            let before = Fleet::Fleet.Readme.Manifest(try await Fleet.Application.Release.Derived.git(["-C", root, "show", "\(parent):Package.swift"]))
            let after = Fleet::Fleet.Readme.Manifest(try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(root)/Package.swift")))
            if let broken = Self.broken(before, after) { return .breaking(broken) }
            guard let changes else { return .unread("census has not compared its head with \(tag.name)") }
            guard let change = changes.first(where: { Swift.Bool($0["isBreaking"]) == true }) else {
                return .other("\(differing.split(separator: "\n").count) files changed since \(tag.name), and none breaks")
            }
            return .breaking("its \(Swift.String(change["kind"])) \(Swift.String(change["name"])) changed since \(tag.name)")
        }

        static func broken(_ before: Fleet::Fleet.Readme.Manifest, _ after: Fleet::Fleet.Readme.Manifest) -> Swift.String? {
            let kept = Swift.Set(after.products.map(\.name))
            let dropped = before.products.map(\.name).filter { !kept.contains($0) }
            if !dropped.isEmpty { return "it has no product \(dropped.joined(separator: ", ")) any more" }
            let gone = before.traits.filter { !after.traits.contains($0) }
            if !gone.isEmpty { return "it has no trait \(gone.joined(separator: ", ")) any more" }
            let closed = before.enabled.filter { !after.enabled.contains($0) }
            return closed.isEmpty ? nil : "its trait \(closed.joined(separator: ", ")) is no longer on by default"
        }

        private func records(of names: [Swift.String]) async throws(Fleet::Fleet.Error) -> [Swift.String: Fleet.Application.Release.Record] {
            let interfaces = interfaces
            let read: [Swift.Result<Fleet.Application.Release.Record?, Fleet::Fleet.Error>] = await Async.Fanout(jobs: 8).map(names) { name in
                do throws(Fleet::Fleet.Error) {
                    let text: Swift.String?
                    if interfaces.isEmpty {
                        guard let slug = Fleet::Fleet.Repository.Slug(name) else { throw .configuration("\(name) is no repository") }
                        text = try await Fleet.Application.Readme.fetched(Fleet::Fleet.Readme.Interface.location(of: slug), what: "the interface record of \(name)")
                    } else {
                        let file = try Fleet.Application.Compose.path("\(interfaces)/\(name)/interface.json")
                        text = File(file).stat.isFile ? try Fleet::Fleet.Composition.text(at: file) : nil
                    }
                    return .success(try text.map { text throws(Fleet::Fleet.Error) in try .init(text, of: name) })
                } catch {
                    return .failure(error)
                }
            }
            var records: [Swift.String: Fleet.Application.Release.Record] = [:]
            for (name, record) in zip(names, read) { records[name] = try Fleet.Application.given(record) }
            return records
        }

        private func read<Value: Sendable>(
            _ heads: [Swift.String: Swift.String],
            in fleet: Swift.String,
            _ body: @escaping @Sendable (_ root: Swift.String) throws(Fleet::Fleet.Error) -> Value
        ) async throws(Fleet::Fleet.Error) -> [(name: Swift.String, value: Value)] {
            let read: [Swift.Result<(name: Swift.String, value: Value), Fleet::Fleet.Error>] = await Async.Fanout(jobs: 8).map(heads.sorted { $0.key < $1.key }) { name, head in
                do throws(Fleet::Fleet.Error) {
                    let root = try await fetch(name, at: head, in: fleet)
                    return .success((name, try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in try body(root) }))
                } catch {
                    return .failure(error)
                }
            }
            return try read.map { value throws(Fleet::Fleet.Error) in try Fleet.Application.given(value) }
        }

        private func takes(at heads: [Swift.String: Swift.String], in fleet: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String: Swift.Set<Swift.String>] {
            let read = try await read(heads, in: fleet) { root throws(Fleet::Fleet.Error) in
                Self.takes(in: try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(root)/Package.swift")))
            }
            return read.reduce(into: [:]) { $0[$1.name] = $1.value.intersection(heads.keys).subtracting([$1.name]) }
        }

        static func takes(in manifest: Swift.String) -> Swift.Set<Swift.String> {
            Swift.Set(
                Fleet::Fleet.Composition.Taken.taken(in: manifest).compactMap { taken in
                    let parts = Fleet.Application.Release.key(taken.address).split(separator: "/")
                    return parts.count == 4 ? parts.suffix(2).joined(separator: "/") : nil
                }
            )
        }

        private func sources(
            at heads: [Swift.String: Swift.String],
            in fleet: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (modules: [Swift.String: Swift.String], imports: [Swift.String: [Fleet::Fleet.Composition.Imported]]) {
            var modules: [Swift.String: Swift.String] = [:]
            var imports: [Swift.String: [Fleet::Fleet.Composition.Imported]] = [:]
            for (name, source) in try await read(heads, in: fleet, Self.imports(in:)) {
                for module in source.modules { modules[module] = name }
                imports[name] = source.imports
            }
            return (modules, imports)
        }

        @Sendable private static func imports(in root: Swift.String) throws(Fleet::Fleet.Error) -> (modules: [Swift.String], imports: [Fleet::Fleet.Composition.Imported]) {
            let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(root)/Package.swift"))
            let unmarked: Fleet::Fleet.Composition.Imported.Reach = text.contains("InternalImportsByDefault") ? .hidden : .shown
            var modules: [Swift.String] = []
            var imports: [Fleet::Fleet.Composition.Imported] = []
            for path in Fleet::Fleet.Readme.Manifest(text).sources {
                modules.append(Package::Package.Module(of: path.split(separator: "/").suffix(1).joined()).name)
                guard File(try Fleet.Application.Compose.path("\(root)/\(path)")).stat.isDirectory else { continue }
                for file in try Fleet.Application.Allocations.swiftFiles(under: "\(root)/\(path)") {
                    imports += Fleet::Fleet.Composition.Imported.imports(
                        in: try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(file)),
                        unmarked: unmarked
                    )
                }
            }
            return (modules, imports)
        }

        private func fetch(_ name: Swift.String, at head: Swift.String, in fleet: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            guard let slug = Fleet::Fleet.Repository.Slug(name) else { throw .configuration("\(name) is no repository") }
            let folder = "\(fleet)/\(head)"
            try await Fleet.Application.Sweep.fetch(slug.name, at: .init(sha: head, owner: slug.owner), into: folder, site: site)
            return "\(folder)/\(slug.name)"
        }

        private static func name(_ text: Swift.String) -> Swift.String {
            (text.contains("/") ? text : "\(Fleet.organization)/\(text)").lowercased()
        }

        private static func rows(_ readiness: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String: JSON] {
            let document: JSON
            do throws(JSON.Error) {
                document = try JSON.parse(readiness)
            } catch {
                throw .configuration("census's readiness is not JSON: \(error)")
            }
            guard let rows = document.rows(named: "ready") else { throw .configuration("census's readiness holds no ready array") }
            return rows.reduce(into: [:]) { $0[Swift.String($1["repository"]).lowercased()] = $1 }
        }
    }
#endif
