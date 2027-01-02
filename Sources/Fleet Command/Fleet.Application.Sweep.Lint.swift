#if Command
    package import Command
    import Console
    import File_System
    import Git
    import JSON
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Policy
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Lint: Sendable, Command::Command.`Protocol` {
            package var shard: Swift.Int = 1
            package var work: Swift.String = "work"
            package var rule: Swift.String = ""
            package var inventory: Swift.String = ""
            package var roles: Swift.String = ""
            package var deadline: Swift.Int = 18000
        }
    }

    extension Fleet.Application.Sweep.Lint {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "lint",
                abstract: "Lint the repositories of one shard at the sweep's heads.",
                discussion: """
                    The work directory holds lint.json ({"shards": [[names]]}) and heads.json. Each repository of the \
                    shard is fetched into <work>/lintfleet, and two checks run, both as advisory: the lint of the \
                    sources (rule codes ci -- source: swift-format, SwiftLint and rule's own linter) and the repository \
                    rules (rule codes ci -- package validate). A repository whose row in rule.codes' inventory states \
                    ci: per-issue gets the repository rules only. The inventory is fetched once from rule.codes, or read \
                    from --inventory, and both checks read it from <work>/inventory.json; census's roles likewise, from --roles, at \
                    <work>/roles.json. A finding opens no issue: the record keeps each \
                    repository's counts. A repository with an unimported product finding has its dependencies resolved and its \
                    sources linted again, because why a product is needed without an import is read in the dependency's \
                    sources. It writes one line for each repository to <work>/lint-<shard>.jsonl, and each \
                    check's output to <work>/lintlogs. A repository it reaches after --deadline seconds from its start is not \
                    linted and has no line, as one the shard does not hold: a lint line has no state for a lint not run, \
                    and an unmeasured line would clear the counts the record holds. The exit status is 0 when the lines are written, 2 when the work \
                    directory could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The sweep's work directory (default: work)."))
                Command::Command.Option(\.rule, name: .long(.literal("rule")), placeholder: "file", help: .init(abstract: "The rule program the checks run as (default: this program)."))
                Command::Command.Option(\.inventory, name: .long(.literal("inventory")), placeholder: "file", help: .init(abstract: Fleet::Fleet.Inventory.help))
                Command::Command.Option(\.roles, name: .long(.literal("roles")), placeholder: "file", help: .init(abstract: Fleet::Fleet.Roles.help))
                Command::Command.Option(\.deadline, name: .long(.literal("deadline")), placeholder: "seconds", help: .init(abstract: "The seconds the shard may take (default: 18000)."))
                Command::Command.Positional<Self, Swift.Int>(\.shard, name: "shard", placeholder: "shard", help: .init(abstract: "The shard, counted from 1."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                try await lint()
            } catch {
                Console.Output.error("rule codes sweep lint: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        func lint(site: Swift.String = "https://github.com", clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock()) async throws(Fleet::Fleet.Error) {
            let started = Swift.ContinuousClock.now
            let end = started + .seconds(deadline)
            let work = try Fleet.Application.Sweep.Part.absolute(self.work)
            let shards = try Fleet.Application.Sweep.read("\(work)/lint.json")["shards"].array ?? []
            guard shard >= 1, let named = shards.dropFirst(shard - 1).first?.array else { throw .configuration("lint.json has no shard \(shard)") }
            let names = named.map { Swift.String($0) }
            let heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
            let fleet = "\(work)/lintfleet"
            let logs = "\(work)/lintlogs"
            try Fleet.Application.Compose.make(logs)
            let rule = try Self.program(self.rule)
            let document = try await Fleet::Fleet.Inventory.text(self.inventory)
            let placed = try Fleet::Fleet.Inventory(Swift.Array(document.utf8))
            let copy = "\(work)/inventory.json"
            try Fleet.Application.Compose.write(document, at: copy)
            let roles = "\(work)/roles.json"
            try Fleet.Application.Compose.write(try await Fleet::Fleet.Roles.text(self.roles), at: roles)
            let out = "\(work)/lint-\(shard).jsonl"
            try Fleet.Application.Compose.write("", at: out)
            var lines = ""
            var left = 0
            let graph = try Fleet.Application.Sweep.Listing(in: work) == nil ? [] : try Fleet.Application.Sweep.graph("\(work)/graph.json")
            let version = graph.isEmpty ? "" : try await Fleet.Application.Sweep.step(["swift", "--version"], until: end).out
            let measuring = Fleet.Application.Sweep.Measuring(
                graph: graph.reduce(into: [:]) { $0[$1.name] = $1 },
                version: version,
                machine: Fleet.Application.Compose.platformName
            )
            let listed = try Fleet.Application.Sweep.Listing.Shard(in: work, id: "lint-\(shard)", measuring: measuring, kinds: ["lint"])
            let pinned = Fleet.Application.Sweep.Pinned(heads: heads, graph: measuring.graph, directory: "\(work)/lintpinned", versions: listed?.listing.list.resolved)
            let rules = Self.rules(
                listing: Fleet.Application.Version.listing,
                built: Fleet.Application.Version.built,
                revisions: Fleet.Application.Version.revisions
            )
            for name in names {
                let head = heads[name] ?? .init(sha: "")
                let sha = head.sha
                if Swift.ContinuousClock.now >= end {
                    left += 1
                    print("\(name): the shard's time ran out before this repository; it has no line")
                    continue
                }
                let commit = try head.commit(of: name)
                if let kept = try listed?.lines(of: name, owner: head.owner, checks: [("lint", rules)])?.first {
                    lines += kept.reused(at: commit).serialize() + "\n"
                    try Fleet.Application.Compose.write(lines, at: out)
                    print("\(name): reused from \(kept.origin.run)")
                    continue
                }
                do throws(Fleet::Fleet.Error) {
                    try await Fleet.Application.Sweep.fetch(name, at: head, into: fleet, site: site, clock: clock)
                } catch {
                    try Fleet.Application.Compose.write("\(error)\n", at: "\(logs)/\(name).fetch.txt")
                    lines += try Fleet::Fleet.Sweep.Lint.unfetched(name: name, owner: head.owner, sha: commit).written().serialize() + "\n"
                    try Fleet.Application.Compose.write(lines, at: out)
                    continue
                }
                let root = "\(fleet)/\(name)"
                let repository = "\(head.owner)/\(name)"
                if placed[repository]?.ci == "per-issue" {
                    let package = try await Fleet.Application.Sweep.step(
                        [rule, "codes", "ci", "--", "package", "validate", "--repository", repository, "--root", root, "--inventory", copy],
                        until: end
                    )
                    try Fleet.Application.Compose.write(package.out + package.err, at: "\(logs)/\(name).package.txt")
                    if package.late {
                        left += 1
                        print("\(name): \(Self.cut)")
                        Fleet.Application.Sweep.remove(root)
                        continue
                    }
                    let detail = "excepted: its inventory row states ci: per-issue, reproducers its own workflow runs one by one"
                    let line = Fleet::Fleet.Sweep.Lint.excepted(
                        name: name,
                        owner: head.owner,
                        sha: commit,
                        detail: detail,
                        package: package.code,
                        packageFirst: Self.first(package.out + package.err)
                    )
                    lines += try line.written().serialize() + "\n"
                    try Fleet.Application.Compose.write(lines, at: out)
                    print("\(name): \(detail); package \(package.code)")
                    Fleet.Application.Sweep.remove(root)
                    continue
                }
                let t0 = Swift.ContinuousClock.now
                let check = [
                    rule, "codes", "ci", "--", "source", "--repository", repository, "--revision", sha, "--root", root,
                    "--exit-policy", "advisory", "--inventory", copy, "--roles", roles,
                ]
                var source = try await Fleet.Application.Sweep.step(check, until: end)
                if !source.late, Self.reading(source.out, root: root).needsDependencies {
                    if listed != nil { try await pinned.pin(root, to: [name], released: false) }
                    let resolve = try await Fleet.Application.Sweep.step(
                        ["swift", "package", "resolve", "--enable-all-traits"],
                        in: root,
                        until: Swift.min(end, Swift.ContinuousClock.now + .seconds(1200))
                    )
                    try Fleet.Application.Compose.write(resolve.out + resolve.err, at: "\(logs)/\(name).resolve.txt")
                    for file in [Fleet.Application.Sweep.Pinned.file, Fleet.Application.Sweep.Pinned.listed] where listed != nil {
                        Fleet.Application.Sweep.remove("\(root)/\(file)")
                    }
                    if resolve.code == 0 {
                        source = try await Fleet.Application.Sweep.step(check, until: end)
                    } else {
                        print("\(name): swift package resolve ended with \(resolve.code); the lint stands without the dependencies")
                    }
                }
                try Fleet.Application.Compose.write(source.out, at: "\(logs)/\(name).source.json")
                try Fleet.Application.Compose.write(source.err, at: "\(logs)/\(name).source.txt")
                for line in Self.said(source.err) { print("\(name): \(line)") }
                let package = try await Fleet.Application.Sweep.step(
                    [rule, "codes", "ci", "--", "package", "validate", "--repository", repository, "--root", root, "--inventory", copy],
                    until: end
                )
                try Fleet.Application.Compose.write(package.out + package.err, at: "\(logs)/\(name).package.txt")
                if source.late || package.late {
                    left += 1
                    print("\(name): \(Self.cut)")
                    Fleet.Application.Sweep.remove(root)
                    continue
                }
                let seconds = Swift.Int((Swift.ContinuousClock.now - t0).components.seconds)
                let lint = Self.reading(source.out, root: root)
                let line = lint.line(
                    name: name,
                    owner: head.owner,
                    sha: commit,
                    source: source.code,
                    package: package.code,
                    first: Self.first(source.err),
                    packageFirst: Self.first(package.out + package.err),
                    seconds: seconds
                )
                lines += try line.written().serialize() + "\n"
                try listed?.keep(try line.written(), as: "lint", of: name, owner: head.owner, check: rules)
                try Fleet.Application.Compose.write(lines, at: out)
                print("\(name): source \(source.code), package \(package.code), \(try line.findings.written().serialize()), unmeasured \(lint.unmeasured.count), \(seconds) s")
                Fleet.Application.Sweep.remove(root)
            }
            print("shard \(shard): \(names.count - left) of \(names.count) repositories in \((Swift.ContinuousClock.now - started).components.seconds) s")
        }

        static func rules(
            listing: Swift.String,
            built: Swift.String,
            revisions: [Swift.String: Swift.String],
            folders: [Swift.String] = Fleet::Fleet.Policy.current.rules
        ) -> Swift.String {
            listing.isEmpty ? "lint:commit \(built)" : Fleet::Fleet.Sweep.Lint.Identity.id(listing: listing, revisions: revisions, rules: folders)
        }

        static func program(_ stated: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String {
            stated.isEmpty ? "\(try Fleet::Fleet.Source.Application.Executable.path())" : stated
        }

        static let cut = "the shard's time ran out while this repository was linted; it has no line"

        static func reading(_ text: Swift.String, root: Swift.String) -> Fleet::Fleet.Sweep.Lint {
            var report: JSON = .null
            do { report = try JSON.parse(text) } catch {}
            return Fleet::Fleet.Sweep.Lint(report: report, root: root)
        }

        static func said(_ text: Swift.String) -> [Swift.String] {
            text.split(separator: "\n").filter { $0.hasPrefix("rule codes lint: ") }.map(Swift.String.init)
        }

        static func first(_ text: Swift.String) -> Swift.String {
            text.split(separator: "\n").first { !$0.allSatisfy(\.isWhitespace) }.map(Swift.String.init) ?? ""
        }

        package static func run(_ program: [Swift.String]) async throws(Fleet::Fleet.Error) -> (code: Swift.Int, out: Swift.String, err: Swift.String, signal: Swift.Int?) {
            let output = try await ended(program)
            let code: Swift.Int
            var signal: Swift.Int?
            switch output.status {
            case .exited(let value): code = Swift.Int(value)

            case .signaled(let value):
                code = 128 + Swift.Int(value)
                signal = Swift.Int(value)

            case .stopped(let value): code = 128 + Swift.Int(value)
            }
            return (code, output.output, output.error, signal)
        }

        static func ended(_ program: [Swift.String]) async throws(Fleet::Fleet.Error) -> Process.Output {
            try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) -> Process.Output in
                do throws(Process.Error) {
                    return try Fleet.Application.spawn(
                        .init(executable: Package.Manager.launcher, arguments: program, environment: Fleet.Application.Sweep.Pinned.environment(naming: nil), stdout: .pipe, stderr: .pipe)
                    )
                } catch {
                    throw .process("cannot run \(program.prefix(5).joined(separator: " ")): \(error)")
                }
            }
        }
    }
#endif
