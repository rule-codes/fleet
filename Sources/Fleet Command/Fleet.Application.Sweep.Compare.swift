#if Command
    package import Command
    import Console
    import File_System
    import Git
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Compare: Sendable, Command::Command.`Protocol` {
            package var before: Swift.String = ""
            package var after: Swift.String = ""
            package var platforms: [Swift.String] = []
            package var sweeps: Swift.String = "work/sweeps"
        }
    }

    extension Fleet.Application.Sweep.Compare {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "compare",
                abstract: "Say of each dependent of a changed repository whether the change broke it.",
                discussion: """
                    <before> and <after> are the digests of the two lists that rule codes sweep change made, and --sweeps \
                    a checkout of the branch sweeps, which holds the records of the sweeps that measured them. Each \
                    dependent is passed (its tests pass after, whatever it was before), broken (they pass before and fail \
                    after), red (they failed before too) or unchecked (none of these is proven), with the reason and the platform. \
                    A dependent without a result on a platform of --platform is unchecked; a platform a package is not for \
                    does not count. The answer is written to comparisons/<repository>-<before>-<after>.json there, the \
                    commits cut to 12 characters: {"passed", "name", "owner", "before", "after", "dependents": [{"name", \
                    "owner", "outcome", "reason"}]}. Where the lists differ in several repositories, one such file is written for \
                    each, with the dependents of the whole set and "together": [{"repository", "before", "after"}]. The exit status is 0 when every dependent passed, 1 when one did \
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

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                let comparisons = try comparisons()
                let files = try Self.write(comparisons, to: sweeps)
                let dependents = comparisons.prefix(1).flatMap(\.dependents)
                for dependent in dependents {
                    print("\(dependent.owner)/\(dependent.name): \(dependent.outcome)\(dependent.reason.map { " (\($0))" } ?? "")")
                }
                let passed = comparisons.allSatisfy(\.passed)
                print("\(passed ? "passed" : "not passed"), \(dependents.count) dependents, in \(files.joined(separator: " and "))")
                code = passed ? 0 : 1
            } catch {
                Console.Output.error("rule codes sweep compare: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        static func write(_ comparisons: [Sweep::Sweep.Comparison], to sweeps: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            try Fleet.Application.Compose.make("\(sweeps)/comparisons")
            var files: [Swift.String] = []
            for comparison in comparisons {
                let file = "comparisons/\(comparison.name)-\(comparison.before.description.prefix(12))-\(comparison.after.description.prefix(12)).json"
                let json = try json(comparison, together: comparisons.count > 1 ? comparisons : [])
                try Fleet.Application.Compose.write(json.serialize() + "\n", at: "\(sweeps)/\(file)")
                files.append(file)
            }
            return files
        }

        static func json(_ comparison: Sweep::Sweep.Comparison, together: [Sweep::Sweep.Comparison] = []) throws(Fleet::Fleet.Error) -> JSON {
            var members = [("passed", JSON.bool(comparison.passed))]
            if let object = try comparison.written().object { members += object.map { ($0.key, $0.value) } }
            guard !together.isEmpty else { return .object(members) }
            let set = together.map { each in
                JSON.object([
                    ("repository", .string("\(each.owner)/\(each.name)")), ("before", .string(each.before.description)),
                    ("after", .string(each.after.description)),
                ])
            }
            return .object(members + [("together", .array(set))])
        }

        func comparisons() throws(Fleet::Fleet.Error) -> [Sweep::Sweep.Comparison] {
            guard !platforms.isEmpty else { throw .configuration("--platform names no platform") }
            func list(_ digest: Swift.String) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.List {
                try .init(json: try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(sweeps)/\(Fleet::Fleet.Sweep.List.file(try Fleet::Fleet.Sweep.List.digest(digest)))")))
            }
            return try list(before).compared(with: try list(after), on: platforms, before: try results(of: before), after: try results(of: after))
        }

        func results(of digest: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String: [Sweep::Sweep.Result]] {
            var results: [Swift.String: [Sweep::Sweep.Result]] = [:]
            for platform in platforms {
                let folder = "\(sweeps)/records/\(platform)-probe"
                guard File(try Fleet.Application.Compose.path(folder)).stat.isDirectory else { continue }
                for file in try Fleet.Application.Sweep.Graph.entries(of: folder).sorted() where file.hasSuffix(".json") {
                    let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(folder)/\(file)"))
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
