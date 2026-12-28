#if Command
    import NIST_FIPS_180
    package import Command
    import Git
    import JSON
    import Product_Macro
    package import Fleet
    import Fleet_Sweep

    extension Fleet.Application.Release {
        @Memberwise
        package struct Plan: Sendable, Command::Command.`Protocol` {
            package var list: Swift.String = ""
            package var measured: Swift.String = ""
            package var ready: Swift.String = ""
            package var into: Swift.String = "release"
            package var site: Swift.String = "https://github.com"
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
                    package of rule-codes the list does not release, or when rule codes release check refuses a row. \
                    Otherwise it writes <into>/plan.json: the package, its version, its commit and its release commit, \
                    each package after everything it takes. The command makes no tag. The exit status is 0 when the plan \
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
                refusals += readiness.missing(entry.repository, at: entry.sha.description).map { "\(entry.name): \($0)" }
            }
            guard refusals.isEmpty else { return Self.refused(refusals) }
            let derived = try await Fleet.Application.Release.Derived(list, in: root, site: site)
            for (name, reasons) in derived.refusals.sorted(by: { $0.key < $1.key }) { refusals += reasons.map { "\(name): \($0)" } }
            guard refusals.isEmpty else { return Self.refused(refusals) }
            try Fleet.Application.Compose.write(Fleet.Application.Release.Step.text(derived.steps), at: plan)
            for (index, step) in derived.steps.enumerated() { print("\(index + 1)\t\(step.name)\t\(step.version)\t\(step.sha)") }
            print("\(derived.steps.count) tags, of the list \(list.digest.hex), in \(plan)")
            return true
        }

        private static func refused(_ refusals: [Swift.String]) -> Swift.Bool {
            for refusal in refusals { print(refusal) }
            print("the release may not start, for \(refusals.count) reasons")
            return false
        }

        static func differences(between list: Fleet::Fleet.Sweep.List, and measured: Fleet::Fleet.Sweep.List) -> [Swift.String] {
            func rows(_ list: Fleet::Fleet.Sweep.List) -> [Swift.String: Fleet::Fleet.Sweep.List.Entry] {
                Swift.Dictionary(list.entries.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
            }
            let (named, held) = (rows(list), rows(measured))
            return Swift.Set(named.keys).union(held.keys).sorted().compactMap { name in
                guard let entry = named[name] else { return "\(name): the sweeps measured it, and the list does not name it" }
                guard let other = held[name] else { return "\(name): the list names it, and the sweeps did not measure it" }
                return entry == other ? nil : "\(name): the list has \(entry.json.serialize()), and the sweeps measured \(other.json.serialize())"
            }
        }
    }
#endif
