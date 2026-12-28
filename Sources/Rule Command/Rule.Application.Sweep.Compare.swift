#if Command
    package import Command
    import Console
    import File_System
    import Git
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Rule
    import Rule_Composition
    import Rule_Sweep
    import Sweep

    extension Rule.Application.Sweep {
        @Memberwise
        package struct Compare: Sendable, Command::Command.`Protocol` {
            package var before: Swift.String = ""
            package var after: Swift.String = ""
            package var platforms: [Swift.String] = []
            package var sweeps: Swift.String = "work/sweeps"
        }
    }

    extension Rule.Application.Sweep.Compare {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "compare",
                abstract: "Say of each dependent of a changed repository whether the change broke it.",
                discussion: """
                    <before> and <after> are the digests of the two lists that rule codes sweep change made, and --sweeps \
                    a checkout of the branch sweeps, which holds the records of the sweeps that measured them. Each \
                    dependent is passed (its tests pass before and after), broken (they pass before and not after), red \
                    (they failed before too) or unchecked (not proven before or after), with the reason and the platform. \
                    A dependent without a result on a platform of --platform is unchecked; a platform a package is not for \
                    does not count. The answer is written to comparisons/<repository>-<before>-<after>.json there, the \
                    commits cut to 12 characters: {"passed", "name", "owner", "before", "after", "dependents": [{"name", \
                    "owner", "outcome", "reason"}]}. The exit status is 0 when every dependent passed, 1 when one did \
                    not, 2 when a list or a record could not be read. The lists hold public repositories only, so a \
                    private dependent is neither measured nor named: whoever knows the private ones counts each that the \
                    answer does not list as unchecked, and the whole passes only when none is missing.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option<Self, Swift.String>.Many(
                    \.platforms,
                    name: .long(.literal("platform")),
                    placeholder: "platform",
                    help: .init(abstract: "A platform whose sweeps measured both lists. Repeat it.")
                )
                Command::Command.Option(\.sweeps, name: .long(.literal("sweeps")), placeholder: "directory", help: .init(abstract: "A checkout of the branch sweeps (default: work/sweeps)."))
                Command::Command.Positional<Self, Swift.String>(\.before, name: "before", placeholder: "digest", help: .init(abstract: "The list before the change."))
                Command::Command.Positional<Self, Swift.String>(\.after, name: "after", placeholder: "digest", help: .init(abstract: "The list after the change."))
            }
        }

        package mutating func run() async throws(Rule::Rule.Error) {
            let code: Swift.Int32
            do throws(Rule::Rule.Error) {
                let comparison = try comparison()
                let file = "comparisons/\(comparison.name)-\(comparison.before.description.prefix(12))-\(comparison.after.description.prefix(12)).json"
                try Rule.Application.Compose.make("\(sweeps)/comparisons")
                try Rule.Application.Compose.write(Self.json(comparison).serialize() + "\n", at: "\(sweeps)/\(file)")
                for dependent in comparison.dependents {
                    print("\(dependent.owner)/\(dependent.name): \(dependent.outcome)\(dependent.reason.map { " (\($0))" } ?? "")")
                }
                print("\(comparison.passed ? "passed" : "not passed"), \(comparison.dependents.count) dependents, in \(file)")
                code = comparison.passed ? 0 : 1
            } catch {
                Console.Output.error("rule codes sweep compare: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        static func json(_ comparison: Sweep::Sweep.Comparison) -> JSON {
            .object([("passed", .bool(comparison.passed))] + (comparison.json.object ?? []).map { ($0.key, $0.value) })
        }

        func comparison() throws(Rule::Rule.Error) -> Sweep::Sweep.Comparison {
            guard !platforms.isEmpty else { throw .configuration("--platform names no platform") }
            func list(_ digest: Swift.String) throws(Rule::Rule.Error) -> Rule::Rule.Sweep.List {
                try .init(json: try Rule::Rule.Composition.text(at: try Rule.Application.Compose.path("\(sweeps)/\(Rule::Rule.Sweep.List.file(try Rule::Rule.Sweep.List.digest(digest)))")))
            }
            return try list(before).compared(with: try list(after), on: platforms, before: try results(of: before), after: try results(of: after))
        }

        func results(of digest: Swift.String) throws(Rule::Rule.Error) -> [Swift.String: [Sweep::Sweep.Result]] {
            var results: [Swift.String: [Sweep::Sweep.Result]] = [:]
            for platform in platforms {
                let folder = "\(sweeps)/records/\(platform)-probe"
                guard File(try Rule.Application.Compose.path(folder)).stat.isDirectory else { continue }
                for file in try Rule.Application.Sweep.Graph.entries(of: folder).sorted() where file.hasSuffix(".json") {
                    let text = try Rule::Rule.Composition.text(at: try Rule.Application.Compose.path("\(folder)/\(file)"))
                    guard text.prefix(200).contains(digest) else { continue }
                    do throws(JSON.Error) {
                        let record = try JSON.parse(text)
                        guard Swift.String(record["list"]) == digest else { continue }
                        for result in record["results"].array ?? [] { results[platform, default: []].append(try .init(json: result)) }
                    } catch {
                        throw .configuration("the record \(file) cannot be read: \(error)")
                    }
                }
            }
            return results
        }
    }
#endif
