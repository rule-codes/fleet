#if Command
    package import Command
    import Console
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Application.Sweep {
        package struct Fixture: Sendable, Command::Command.`Protocol` {
            package var check: Swift.String
            package var into: Swift.String
            package var passing: Swift.Bool

            package init(check: Swift.String = "", into: Swift.String = "fixture", passing: Swift.Bool = false) {
                self.check = check
                self.into = into
                self.passing = passing
            }
        }
    }

    extension Fleet.Application.Sweep.Fixture {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "fixture",
                abstract: "Write the work of the package that must fail, for one check of a sweep.",
                discussion: """
                    It writes heads.json, graph.json, plan.json (its part and its group are named fixture) and the \
                    shard 1 of checks.json, lint.json, hidden.json, places.json and break.json into --into, and the package must-fail \
                    as a git checkout into the folder the check reads it from (fleet/, checkfleet/, reportfleet/ or \
                    lintfleet/; a copy in pinned/ or reportpinned/ for the checks of checkfleet/ and reportfleet/, and inventory.json and reasons.json, which holds no reason, for allocations, validate and reports; reasons.json for traps, waivers and break too), so that the sweep's \
                    commands measure it as they measure a repository. It fails for one stated reason per check: a \
                    failing test or a build error (the platforms), a README that asks for a version that does not exist (fetch), a call over its limit (allocations), README-161 \
                    (validate), a README section that the generator does not write (readme), a function no test runs (coverage), a law function no test runs (laws), a conformance not declared \
                    (conformances), an import of Foundation (lint), and, in one package, a function that reads global \
                    storage (hidden) and one that can change executor (hops), and, in one package, a force unwrap of an argument (traps) and an \
                    unchecked conformance to Sendable (waivers), or a function whose result no test looks at (break). The checks interface, readme, coverage, laws, conformances and standard (or \
                    reports) get a second package, must-not-build, whose manifest states an error, the reason for interface, and a third, \(Fleet::Fleet.Sweep.Fixture.standard), \
                    which leaves a part of its document neither shown nor left out (standard). With \
                    --passing they do not fail, for a trial of the judgement. rule codes sweep judge reads what was \
                    measured. The exit status is 0, or 2 when the files could not be written.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.check, name: .long(.literal("check")), placeholder: "check", help: .init(abstract: "A platform of the sweep, reports, or a check."))
                Command::Command.Option(\.into, name: .long(.literal("into")), placeholder: "directory", help: .init(abstract: "The directory to write (default: fixture)."))
                Command::Command.Flag(\.passing, name: .long(.literal("passing")), help: .init(abstract: "Write the package that does not fail."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                guard !check.isEmpty else { throw .configuration("--check names no check") }
                let kind = Fleet::Fleet.Sweep.Fixture(check: check)
                let fleet =
                    switch kind {
                    case .allocations, .hidden, .places, .breaks: "checkfleet"
                    case .reports: "reportfleet"
                    case .lint: "lintfleet"
                    case .tests, .build, .fetch: "fleet"
                    }
                var shas: [(name: Swift.String, sha: Swift.String)] = []
                for name in kind.packages {
                    let files =
                        switch name {
                        case Fleet::Fleet.Sweep.Fixture.unbuilt: kind.unbuildable(broken: !passing)
                        case Fleet::Fleet.Sweep.Fixture.standard: Fleet::Fleet.Sweep.Fixture.tagged
                        default: kind.files(broken: !passing)
                        }
                    let sha = try await Self.repository(
                        "\(into)/\(fleet)/\(name)",
                        earlier: name == Fleet::Fleet.Sweep.Fixture.name ? kind.earlier : [],
                        files: files
                    )
                    shas.append((name, sha))
                }
                if fleet == "checkfleet" || fleet == "reportfleet" {
                    for name in kind.packages {
                        let pinned = "\(into)/\(kind == .reports ? "reportpinned" : "pinned")/\(name)"
                        Fleet.Application.Sweep.remove(pinned)
                        let end = Swift.ContinuousClock.now + .seconds(120)
                        let cloned = try await Fleet.Application.Sweep.step(["git", "clone", "-q", "\(into)/\(fleet)/\(name)", pinned], until: end)
                        guard cloned.code == 0 else { throw .process("git could not copy \(name): \(cloned.err)") }
                    }
                }
                if kind == .allocations || kind == .reports {
                    try Fleet.Application.Compose.write(Self.inventory(broken: !passing).serialize(), at: "\(into)/inventory.json")
                }
                if kind == .allocations || kind == .reports || kind == .places || kind == .breaks {
                    try Fleet.Application.Compose.write(Self.reasons(of: kind.packages).serialize(), at: "\(into)/\(Fleet.Application.Sweep.Reasons.name)")
                }
                for file in Self.work(shas: shas) {
                    try Fleet.Application.Compose.write(file.json.serialize(), at: "\(into)/\(file.name)")
                }
                print("fixture: \(shas.map { "\($0.name) at \($0.sha)" }.joined(separator: ", ")) for the check \(check)")
            } catch {
                Console.Output.error("rule codes sweep fixture: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        static func repository(
            _ root: Swift.String,
            earlier: [(path: Swift.String, text: Swift.String)],
            files: [(path: Swift.String, text: Swift.String)]
        ) async throws(Fleet::Fleet.Error) -> Swift.String {
            Fleet.Application.Sweep.remove(root)
            try Fleet.Application.Compose.make(root)
            let end = Swift.ContinuousClock.now + .seconds(120)
            func git(_ command: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String {
                let ran = try await Fleet.Application.Sweep.step(
                    ["git", "-C", root, "-c", "user.name=rule", "-c", "user.email=rule@rule.codes"] + command,
                    until: end
                )
                guard ran.code == 0 else { throw .process("git could not write \(root): \(ran.err)") }
                return ran.out
            }
            _ = try await git(["init", "-q", "-b", "main"])
            for (commit, message) in [(earlier, "Before the package that must fail"), (files, "The package that must fail")] where !commit.isEmpty {
                for file in commit {
                    let path = "\(root)/\(file.path)"
                    let folder = path.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")
                    try Fleet.Application.Compose.make(folder)
                    try Fleet.Application.Compose.write(file.text, at: path)
                }
                _ = try await git(["add", "-A"])
                _ = try await git(["commit", "-q", "-m", message])
            }
            return Swift.String(try await git(["rev-parse", "HEAD"]).filter { !$0.isWhitespace })
        }

        static func inventory(broken: Swift.Bool) -> JSON {
            let excludes = Fleet::Fleet.Sweep.Fixture.excludes(broken: broken).map { exclusion in
                JSON.object([
                    ("what", .array(exclusion.what.map { .string($0) })), ("reason", .string(exclusion.reason)), ("detail", .string(exclusion.detail)),
                ])
            }
            return .object([
                (
                    "placement",
                    .array([
                        .object([("repository", .string("\(Fleet.organization)/\(Fleet::Fleet.Sweep.Fixture.name)")), ("readme", .string("E"))]),
                        .object([
                            ("repository", .string("\(Fleet.organization)/\(Fleet::Fleet.Sweep.Fixture.standard)")), ("class", .string("standard")),
                            ("excludes", .array(excludes)),
                        ]),
                    ])
                )
            ])
        }

        static func reasons(of names: [Swift.String]) -> JSON {
            let rows = names.map { JSON.object([("repository", .string("\(Fleet.organization)/\($0)")), ("known", .bool(true)), ("reasons", .array([]))]) }
            return .object([("repositories", .array(rows))])
        }

        static func work(shas: [(name: Swift.String, sha: Swift.String)]) -> [(name: Swift.String, json: JSON)] {
            let names = JSON.array(shas.map { .string($0.name) })
            let heads = shas.map { package in
                JSON.object([("name", .string(package.name)), ("owner", .string(Fleet.organization)), ("sha", .string(package.sha))])
            }
            let graph = shas.map { package in
                JSON.object([
                    ("name", .string(package.name)), ("sha", .string(package.sha)), ("class", .string("")), ("platforms", .string("")),
                    ("target", .string("")), ("files", .number(2)), ("dependencies", .array([])), ("nested", .array([])), ("outside", .array([])),
                ])
            }
            let part = JSON.object([("id", "fixture"), ("members", names), ("tested", names)])
            let shards = JSON.object([("shards", .array([names])), ("keys", .object([]))])
            return [
                ("heads.json", .array(heads)),
                ("graph.json", .array(graph)),
                ("plan.json", .object([("parts", .array([part]))])),
                ("checks.json", shards),
                ("lint.json", shards),
                ("hidden.json", shards),
                ("places.json", shards),
                ("break.json", shards),
            ]
        }
    }
#endif
