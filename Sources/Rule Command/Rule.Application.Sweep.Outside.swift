#if Command
    package import Command
    import Console
    import Git
    import Package_Manager_Model
    import Process
    import Process_Current
    import Product_Macro
    package import Rule
    import Rule_Composition
    import Rule_Sweep
    import Version

    extension Rule.Application.Sweep {
        @Memberwise
        package struct Outside: Sendable, Command::Command.`Protocol` {
            package var list: Swift.String = ""
            package var into: Swift.String = "work/outside"
        }
    }

    extension Rule.Application.Sweep.Outside {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "outside",
                abstract: "Resolve a list of commits anew and name each package from outside whose version is no longer the list's.",
                discussion: """
                    <list> is a list as rule codes sweep list writes it. Its repositories are fetched at their commits, and \
                    one package that holds them all, as the one that gave the list its versions, is resolved without a \
                    cache and without a pin file. A package from outside that comes out at another version is named with \
                    both versions and with how many of the list's packages take it. One resolve gives each package what it \
                    would get alone, unless two packages allow the same package from outside up to different versions: \
                    then one package for each such end, with what is beneath it, is resolved by itself too. The exit \
                    status is 0 when every version is the list's, 1 when one is not, 2 when the list could not be read, \
                    fetched or resolved.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.into, name: .long(.literal("into")), placeholder: "directory", help: .init(abstract: "Where the checkouts and the resolves go (default: work/outside)."))
                Command::Command.Positional<Self, Swift.String>(\.list, name: "list", placeholder: "file", help: .init(abstract: "The list, as rule codes sweep list writes it."))
            }
        }

        package mutating func run() async throws(Rule::Rule.Error) {
            let code: Swift.Int32
            do throws(Rule::Rule.Error) {
                let held = try Rule::Rule.Sweep.List(json: try Rule::Rule.Composition.text(at: try Rule.Application.Compose.path(list)))
                let lines = try await Self.lines(of: held, in: into)
                for line in lines { print(line) }
                print(
                    lines.isEmpty
                        ? "each of the \(held.versions.count) packages from outside still resolves to the list's version"
                        : "\(lines.count) packages from outside no longer resolve to the list's version"
                )
                code = lines.isEmpty ? 0 : 1
            } catch {
                Console.Output.error("rule codes sweep outside: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        static func lines(
            of list: Rule::Rule.Sweep.List,
            in folder: Swift.String,
            site: Swift.String = "https://github.com"
        ) async throws(Rule::Rule.Error) -> [Swift.String] {
            Rule.Application.Sweep.remove(folder)
            let fleet = "\(folder)/fleet"
            try Rule.Application.Compose.make(fleet)
            let members = try await Rule.Application.Tag.members(
                list.repositories.map(\.repository),
                at: list.repositories.map { .init(sha: $0.sha.description, owner: $0.owner) },
                tested: Swift.Set(list.rows),
                in: fleet,
                site: site
            )
            let cache = "\(folder)/cache"
            var lines = list.moves(to: try await Rule.Application.Tag.packages(of: members, in: "\(folder)/resolution", cache: cache))
                .map { $0.line(takers: Self.takers(of: $0.name, among: members).count) }
            for (offset, member) in Self.apart(members).enumerated() {
                let alone = try await Rule.Application.Tag.packages(of: Self.beneath(member, among: members), in: "\(folder)/resolution-\(offset + 1)", cache: cache)
                lines += list.moves(to: alone, whole: false)
                    .map { $0.line(takers: Self.takers(of: $0.name, among: members).count) }
                    .filter { !lines.contains($0) }
                    .map { "\(member.name) alone: \($0)" }
            }
            return lines
        }
    }

    extension Rule.Application.Sweep.Outside {
        static func ends(of member: Rule::Rule.Composition.Member) -> [Swift.String: Swift.String] {
            var ends: [Swift.String: Swift.String] = [:]
            for dependency in member.manifest.dependencies {
                guard case .sourceControl(_, let location, let requirement) = dependency.source else { continue }
                let address =
                    switch location {
                    case .remote(let address): "\(address)"
                    case .local(let path): path
                    }
                ends[Self.slug(of: address)] = Self.end(of: requirement)
            }
            return ends
        }

        static func slug(of address: Swift.String) -> Swift.String {
            var address = address.lowercased()
            if address.hasSuffix("/") { address.removeLast() }
            if address.hasSuffix(".git") { address.removeLast(4) }
            return address.split(separator: "/").suffix(2).joined(separator: "/")
        }

        static func end(of requirement: Package::Package.Requirement) -> Swift.String {
            switch requirement {
            case .from(let version), .upToNextMajor(let version): Self.end(before: version.bumped.major)
            case .upToNextMinor(let version): Self.end(before: version.bumped.minor ?? version.bumped.major)
            case .range(let range): "\(range.upper)"
            case .exact(let version): "inclusive(\(version))"
            case .branch(let branch): "\(branch)"
            case .revision(let commit): "\(commit)"
            }
        }

        static func end(before version: Version.Semantic?) -> Swift.String {
            version.map { "exclusive(\($0))" } ?? "unbounded"
        }

        static func apart(_ members: [Rule::Rule.Composition.Member]) -> [Rule::Rule.Composition.Member] {
            let fleet = Swift.Set(members.map { "\($0.name)" })
            var stated: [Swift.String: [Swift.String: [Rule::Rule.Composition.Member]]] = [:]
            for member in members {
                for (name, end) in ends(of: member) where !fleet.contains(Swift.String(name.split(separator: "/").last ?? "")) {
                    stated[name, default: [:]][end, default: []].append(member)
                }
            }
            var chosen: [Swift.String: Rule::Rule.Composition.Member] = [:]
            for ends in stated.values where ends.count > 1 {
                for takers in ends.values {
                    let least = takers.map { (count: beneath($0, among: members).count, member: $0) }
                        .min { ($0.count, "\($0.member.name)") < ($1.count, "\($1.member.name)") }
                    if let least { chosen["\(least.member.name)"] = least.member }
                }
            }
            return chosen.sorted { $0.key < $1.key }.map(\.value)
        }

        static func beneath(_ member: Rule::Rule.Composition.Member, among members: [Rule::Rule.Composition.Member]) -> [Rule::Rule.Composition.Member] {
            var reached: Swift.Set<Swift.String> = ["\(member.name)"]
            var next = [member]
            while let taker = next.popLast() {
                for member in members where taker.dependencies.contains("\(member.name)") && reached.insert("\(member.name)").inserted {
                    next.append(member)
                }
            }
            return members.filter { reached.contains("\($0.name)") }
        }

        static func takers(of name: Swift.String, among members: [Rule::Rule.Composition.Member]) -> Swift.Set<Swift.String> {
            let direct = members.filter { ends(of: $0)[name] != nil }.map(\.name)
            return Swift.Set((direct + Rule::Rule.Composition.dependents(of: Swift.Set(direct), among: members)).map { "\($0)" })
        }
    }
#endif
