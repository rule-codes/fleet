#if Command
    package import Command
    import Console
    import File_System
    import Git
    import JSON
    import NIST_FIPS_180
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
                abstract: "Say of each dependent of the changed repositories whether a change broke it, and which.",
                discussion: """
                    <before> and <after> are the digests of the two lists that rule codes sweep change made, and --sweeps \
                    a checkout of the branch sweeps, which holds the records of the sweeps that measured them, and in groups/ \
                    the changes that lead from the one list to the other, oldest first; without that file they are one change. The \
                    dependents are measured with every change in. One that passes there passed for each change. One that fails \
                    (its tests fail, or what it stands on does not build) is measured without the changes, and if it passes there, \
                    with the older part of them, halving until the change that breaks it is found. Each dependent of each change is then \
                    passed, broken (that change breaks it), red (it failed before the change, by itself or by an older change \
                    of the group) or unchecked (none of these is proven), with the reason and the platform. A platform a package is not for \
                    does not count. The answer is written to comparisons/<repository>-<before>-<after>.json there, the \
                    commits cut to 12 characters: {"passed", "name", "owner", "before", "after", "dependents": [{"name", \
                    "owner", "outcome", "reason"}]}. Where several repositories changed, one such file is written for \
                    each, with "together": [{"repository", "before", "after"}], all that was measured together. Where a further list \
                    must be measured first, it is written to lists/, the last lines are next=<digest> and lacking=<platforms>, and the \
                    dependents it decides are unchecked until this runs again. The exit status is 0 when every dependent passed, 1 when one did \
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
                let verdict = try verdict()
                let comparisons = verdict.comparisons
                let files = try Self.write(comparisons, to: sweeps)
                for line in Self.lines(comparisons) { print(line) }
                let passed = comparisons.allSatisfy(\.passed)
                let dependents = Swift.Set(comparisons.flatMap(\.dependents).map { "\($0.owner)/\($0.name)" })
                print("\(passed ? "passed" : "not passed"), \(dependents.count) dependents, in \(files.joined(separator: " and "))")
                if let next = verdict.next {
                    try Fleet.Application.Compose.make("\(sweeps)/lists")
                    try Fleet.Application.Compose.write(next.text, at: "\(sweeps)/\(Fleet::Fleet.Sweep.List.file(next.digest))")
                    print("next=\(next.digest.hex)")
                    print("lacking=\(verdict.platforms.joined(separator: " "))")
                }
                code = passed ? 0 : 1
            } catch {
                Console.Output.error("rule codes sweep compare: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        static func lines(_ comparisons: [Sweep::Sweep.Comparison]) -> [Swift.String] {
            func line(_ dependent: Sweep::Sweep.Comparison.Dependent) -> Swift.String {
                "\(dependent.owner)/\(dependent.name): \(dependent.outcome)\(dependent.reason.map { " (\($0))" } ?? "")"
            }
            guard comparisons.count > 1 else { return comparisons.flatMap(\.dependents).map(line) }
            return comparisons.flatMap { comparison in
                let left = comparison.dependents.filter { $0.outcome != .passed }
                let change = "\(comparison.owner)/\(comparison.name) \(comparison.after.description.prefix(12))"
                return ["\(change): \(comparison.dependents.count - left.count) of \(comparison.dependents.count) passed"] + left.map { "  " + line($0) }
            }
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

        func verdict() throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.Batch.Verdict {
            guard !platforms.isEmpty else { throw .configuration("--platform names no platform") }
            func read(_ file: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String {
                try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(sweeps)/\(file)"))
            }
            let (first, last) = (try Fleet::Fleet.Sweep.List.digest(before), try Fleet::Fleet.Sweep.List.digest(after))
            let before = try Fleet::Fleet.Sweep.List(json: try read(Fleet::Fleet.Sweep.List.file(first)))
            let after = try Fleet::Fleet.Sweep.List(json: try read(Fleet::Fleet.Sweep.List.file(last)))
            let file = Fleet::Fleet.Sweep.Batch.file(first, last)
            let isGrouped = File(try Fleet.Application.Compose.path("\(sweeps)/\(file)")).stat.isFile
            let batch: Fleet::Fleet.Sweep.Batch = isGrouped ? try .init(json: try read(file)) : try .init(from: before, to: after)
            guard try batch.list(from: before, with: batch.changes.count, measuring: Swift.Set(before.rows)) == after else {
                throw .configuration("\(file) does not lead from the one list to the other")
            }
            let records = try records()
            return try batch.judged(from: before, on: platforms) { digest throws(Fleet::Fleet.Error) in try Self.results(of: digest.hex, among: records) }
        }

        func records() throws(Fleet::Fleet.Error) -> [(platform: Swift.String, file: Swift.String, text: Swift.String)] {
            var records: [(platform: Swift.String, file: Swift.String, text: Swift.String)] = []
            for platform in platforms {
                let folder = "\(sweeps)/records/\(platform)-probe"
                guard File(try Fleet.Application.Compose.path(folder)).stat.isDirectory else { continue }
                for file in try Fleet.Application.Sweep.Graph.entries(of: folder).sorted() where file.hasSuffix(".json") {
                    records.append((platform, file, try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(folder)/\(file)"))))
                }
            }
            return records
        }

        static func results(
            of digest: Swift.String,
            among records: [(platform: Swift.String, file: Swift.String, text: Swift.String)]
        ) throws(Fleet::Fleet.Error) -> [Swift.String: [Sweep::Sweep.Result]] {
            var results: [Swift.String: [Sweep::Sweep.Result]] = [:]
            for (platform, file, text) in records where text.prefix(200).contains(digest) {
                do throws(JSON.Error) {
                    let record = try JSON.parse(text)
                    guard Swift.String(record["list"]) == digest else { continue }
                    var found = results[platform] ?? []
                    for result in record["results"].array ?? [] { found.append(try .init(json: result)) }
                    results[platform] = found
                } catch {
                    throw .configuration("the record \(file) cannot be read: \(error)")
                }
            }
            return results
        }
    }
#endif
