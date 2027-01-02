#if Command
    import NIST_FIPS_180
    package import Command
    import Git
    import JSON
    import Product_Macro
    import Version
    package import Fleet
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Release {
        @Memberwise
        package struct Plan: Sendable, Command::Command.`Protocol` {
            package var list: Swift.String = ""
            package var measured: Swift.String = ""
            package var ready: Swift.String = ""
            package var into: Swift.String = "release"
            package var site: Swift.String = "https://github.com"
            package var catalogue: Swift.String = ""
            package var interfaces: Swift.String = ""
            package var against: Swift.String = ""
        }
    }

    extension Fleet.Application.Release.Plan {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "plan",
                abstract: "Put the commits of a list in the order their tags are made in, or say why the release may not start.",
                discussion: """
                    --list is the snapshot.json that rule codes tag writes, and --measured the list the sweeps measured, \
                    lists/<digest>.json of the branch sweeps. The release may not start, and the command writes no plan and \
                    names every reason, when census does not call a row ready at the very commit of the list, when the two \
                    lists differ in a row, a commit, a version or a package from outside the fleet, when a row takes a \
                    package of \(Fleet.organization) the list does not release, when rule codes release check refuses a row, when a row that was \
                    released before gets a lower version than rule codes release next computes for it, or that version cannot be \
                    decided, or when a row gets a breaking version and a package that takes it, by census's catalogue, is no row. \
                    Otherwise it writes, into <into>/evidence/<name>/<version>, what a buyer gets \
                    with a release: parts.spdx.json (the package and all it takes, each with version and licence, in SPDX 2.3), \
                    copies.json (lines found that also stand in a package from outside or in a folder of --against, with what \
                    was compared and what such a scan cannot find) and authorship.md (what the history of the package shows \
                    of who made it). Last it writes <into>/plan.json: the package, its version, its commit and its release commit, \
                    each package after everything it takes; a command that stopped before that leaves no plan. The command makes no tag. The exit status is 0 when the plan \
                    was written, 1 when the release may not start, 2 when the command could not do its work.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.list, name: .long(.literal("list")), placeholder: "file", help: .init(abstract: "The list of commits, as rule codes tag writes it."))
                Command::Command.Option(\.measured, name: .long(.literal("measured")), placeholder: "file", help: .init(abstract: "The list the sweeps measured."))
                Command::Command.Option(
                    \.ready,
                    name: .long(.literal("ready")),
                    placeholder: "file",
                    help: .init(abstract: "A local copy of census's readiness (default: fetched from \(Fleet.Application.Tag.Readiness.location)).")
                )
                Command::Command.Option(\.into, name: .long(.literal("into")), placeholder: "directory", help: .init(abstract: "The directory the checkouts and the plan go into (default: release)."))
                Command::Command.Option(
                    \.site,
                    name: .long(.literal("site")),
                    placeholder: "address",
                    help: .init(abstract: "Where the repositories are, as <site>/<owner>/<name> (default: https://github.com).")
                )
                Command::Command.Option(
                    \.catalogue,
                    name: .long(.literal("catalogue")),
                    placeholder: "file",
                    help: .init(abstract: "A local copy of census's catalogue, for a breaking version (default: fetched from rule.codes).")
                )
                Command::Command.Option(
                    \.interfaces,
                    name: .long(.literal("interfaces")),
                    placeholder: "directory",
                    help: .init(abstract: "Local copies of the interface records, as <owner>/<name>/interface.json (default: fetched from rule.codes).")
                )
                Command::Command.Option(
                    \.against,
                    name: .long(.literal("against")),
                    placeholder: "directory",
                    help: .init(abstract: "A directory with one folder per outside source that the scan for copied code compares with too.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let command = self
            await Fleet.Application.Release.ended("plan") { () async throws(Fleet::Fleet.Error) in try await command.planned() }
        }

        func planned() async throws(Fleet::Fleet.Error) -> Swift.Bool {
            guard !measured.isEmpty else { throw .configuration("give --measured, the list the sweeps measured") }
            let root = try Fleet.Application.Tag.root(into)
            let list = try Fleet.Application.Release.list(at: list)
            let plan = "\(root)/plan.json"
            Fleet.Application.Sweep.remove(plan)
            let readiness = try Fleet.Application.Tag.Readiness(
                try await Fleet.Inventory.text(ready, from: Fleet.Application.Tag.Readiness.location, as: "census's readiness", option: "--ready")
            )
            var refusals = Self.differences(between: list, and: try Fleet.Application.Release.list(at: measured))
            for entry in list.repositories where entry.role == .row {
                refusals += readiness.missing(entry.slug.name, at: entry.commit.description).map { "\(entry.name): \($0)" }
            }
            guard refusals.isEmpty else { return Self.refused(refusals) }
            let derived = try await Fleet.Application.Release.Derived(list, in: root, site: site)
            for (name, reasons) in derived.refusals.sorted(by: { $0.key < $1.key }) { refusals += reasons.map { "\(name): \($0)" } }
            refusals += try await versions(list, in: root)
            guard refusals.isEmpty else { return Self.refused(refusals) }
            try await Fleet.Application.Release.Evidence.write(for: derived.steps, of: list, in: root, site: site, against: against)
            try Fleet.Application.Compose.write(Fleet.Application.Release.Step.text(derived.steps), at: plan)
            for (number, step) in zip(1..., derived.steps) { print("\(number)\t\(step.name)\t\(step.version)\t\(step.sha)") }
            print("\(derived.steps.count) tags, of the list \(list.digest.hex), in \(plan)")
            return true
        }

        private static func refused(_ refusals: [Swift.String]) -> Swift.Bool {
            for refusal in refusals { print(refusal) }
            print("the release may not start, for \(refusals.count) reasons")
            return false
        }

        static func differences(between list: Sweep::Sweep.List, and measured: Sweep::Sweep.List) -> [Swift.String] {
            func rows(_ list: Sweep::Sweep.List) -> [Swift.String: Sweep::Sweep.List.Entry] {
                list.entries.reduce(into: [:]) { $0[$1.name.lowercased()] = $1 }
            }
            let (named, held) = (rows(list), rows(measured))
            return Swift.Set(named.keys).union(held.keys).sorted().compactMap { name in
                guard let entry = named[name] else { return "\(name): the sweeps measured it, and the list does not name it" }
                guard let other = held[name] else { return "\(name): the list names it, and the sweeps did not measure it" }
                return entry == other ? nil : "\(name): the list has \(entry.json.serialize()), and the sweeps measured \(other.json.serialize())"
            }
        }
    }

    extension Fleet.Application.Release.Plan {
        func versions(_ list: Sweep::Sweep.List, in root: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            var tags: [Swift.String: Fleet::Fleet.Sweep.Tag] = [:]
            var versions: [Swift.String: Version.Semantic] = [:]
            var pins: [Fleet.Application.Tag.Pin] = []
            for entry in list.repositories where entry.role == .row {
                let name = entry.slug.description.lowercased()
                let listed = try await Fleet.Application.Release.Derived.git(["ls-remote", "\(site)/\(entry.slug)", "refs/tags/*"])
                let tag = Fleet::Fleet.Sweep.Tag.latest(in: listed)
                tags[name] = tag
                versions[name] = entry.version
                pins.append(.init(name: entry.slug.name, sha: entry.commit.description, version: entry.version, earlier: tag?.version))
            }
            guard !tags.isEmpty else { return [] }

            let next = Fleet.Application.Release.Next(ready: ready, interfaces: interfaces, into: root, site: site)
            var refusals: [Swift.String] = []
            for answer in try await next.answers(of: .init(tags: tags, versions: versions)) {
                guard let listed = versions[answer.name] else { continue }
                if answer.step == .unread {
                    refusals.append("\(answer.name): its next version cannot be decided: \(answer.reason)")
                } else if let computed = answer.version, listed < computed {
                    refusals.append("\(answer.name): the list gives it \(listed), and it needs \(computed) or higher: \(answer.reason)")
                }
            }

            guard !Fleet.Application.Tag.Takers.breaking(in: pins).isEmpty else { return refusals }
            let takers = try Fleet.Application.Tag.Takers(
                try await Fleet.Inventory.text(catalogue, from: Fleet.Inventory.catalogue, as: "census's catalogue", option: "--catalogue")
            )
            for note in takers.notes(on: pins) { print(note) }
            for (name, reasons) in takers.reasons(of: pins).sorted(by: { $0.key < $1.key }) { refusals += reasons.map { "\(name): \($0)" } }
            return refusals
        }
    }
#endif
