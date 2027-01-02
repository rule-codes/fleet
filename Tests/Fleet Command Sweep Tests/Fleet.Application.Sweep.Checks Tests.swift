#if Command
    import Fleet_Command_Test_Support
    import Command
    import File_System
    import Git
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Synchronization
    import Fleet_Test_Support
    import Sweep
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Checks {
        @Suite(.instance) struct Test {
            @Test(.hang)
            func `a repository reached after the deadline gets a notrun line for each check, and none is fetched`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-checks-tests", key: "", suffix: "")
                let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-checks-"))"
                defer { Fleet.Application.Sweep.remove(work) }
                try Fleet.Application.Compose.make(work)
                try Fleet.Application.Compose.write(#"{"shards": [["a", "b"]]}"#, at: "\(work)/checks.json")
                try Fleet.Application.Compose.write(
                    #"[{"name": "a", "sha": "aeddc88000000000000000000000000000000000"}, {"name": "b", "owner": "rule-interfaces", "sha": "3c905cd000000000000000000000000000000000"}]"#,
                    at: "\(work)/heads.json"
                )
                try Fleet.Application.Compose.write("[]\n", at: "\(work)/graph.json")

                try await Fleet.Application.Sweep.Checks(shard: 1, work: work, deadline: 0).check()

                for kind in ["allocations", "validate", "unused"] {
                    let text = try Fleet::Fleet.Composition.text(at: File.Path("\(work)/\(kind)-1.jsonl"))
                    let lines = try text.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                    #expect(lines.map { Swift.String($0["name"]) } == ["a", "b"], "\(kind)")
                    #expect(lines.allSatisfy { Swift.String($0["state"]) == "notrun" }, "\(kind)")
                    #expect(lines.allSatisfy { Swift.String($0["detail"]) == Fleet.Application.Sweep.Checks.late }, "\(kind)")
                    #expect(lines.map { Swift.String($0["owner"]) } == ["rule-codes", "rule-interfaces"], "\(kind)")
                }
                #expect(!File.System.Stat.exists(at: File.Path("\(work)/checkfleet/a")))
                for folder in ["userfleet", "reports/unused"] { #expect(File(File.Path("\(work)/\(folder)")).stat.isDirectory, "\(folder)") }
            }

            @Test(.hang)
            func `the hidden-dependency count also writes the hop count of each repository, with the key of its build`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-hidden-tests", key: "", suffix: "")
                let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-hidden-"))"
                defer { Fleet.Application.Sweep.remove(work) }
                try Fleet.Application.Compose.make(work)
                try Fleet.Application.Compose.write(#"{"shards": [["a", "b"]], "keys": {"a": "one", "b": "two"}}"#, at: "\(work)/hidden.json")
                try Fleet.Application.Compose.write(
                    #"[{"name": "a", "sha": "aeddc88000000000000000000000000000000000"}, {"name": "b", "sha": "3c905cd000000000000000000000000000000000"}]"#,
                    at: "\(work)/heads.json"
                )
                try Fleet.Application.Compose.write("[]\n", at: "\(work)/graph.json")

                try await Fleet.Application.Sweep.Checks(shard: 1, work: work, hidden: true, deadline: 0).check()

                for kind in ["hidden", "hops", "secrets"] {
                    let text = try Fleet::Fleet.Composition.text(at: File.Path("\(work)/\(kind)-1.jsonl"))
                    let lines = try text.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                    #expect(lines.map { Swift.String($0["name"]) } == ["a", "b"], "\(kind)")
                    if kind != "secrets" { #expect(lines.map { Swift.String($0["key"]) } == ["one", "two"], "\(kind)") }
                    #expect(lines.allSatisfy { Swift.String($0["state"]) == "notrun" }, "\(kind)")
                }
            }

            @Test(.hang)
            func `the reports, not the checks, write the README line, also for a repository reached after the deadline`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-reports-tests", key: "", suffix: "")
                let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-reports-"))"
                defer { Fleet.Application.Sweep.remove(work) }
                try Fleet.Application.Compose.make(work)
                try Fleet.Application.Compose.write(#"{"shards": [["a"]]}"#, at: "\(work)/checks.json")
                try Fleet.Application.Compose.write(#"[{"name": "a", "sha": "aeddc88000000000000000000000000000000000"}]"#, at: "\(work)/heads.json")

                var reports = Fleet.Application.Sweep.Reports(shard: 1, work: work, deadline: 0)
                try await reports.run()

                for kind in ["interface", "readme", "coverage", "laws", "conformances"] {
                    let text = try Fleet::Fleet.Composition.text(at: File.Path("\(work)/\(kind)-1.jsonl"))
                    let lines = try text.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                    #expect(lines.map { Swift.String($0["name"]) } == ["a"], "\(kind)")
                    #expect(lines.allSatisfy { Swift.String($0["state"]) == "notrun" }, "\(kind)")
                }
            }
        }
    }

    #if !os(Windows)
        extension Fleet.Application.Sweep.Checks.Test {
            typealias Repositories = Fleet.Application.Sweep.Checks.Repositories
            typealias Checks = Fleet.Application.Sweep.Checks

            static let owner = "no\u{0}owner"

            @Test(.hang)
            func `a repository is counted, validated and read for unused names, each by its command in its checkout`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                let lines = try await fleet.check(census: true)
                #expect(Repositories.said(lines["allocations"]) == "green: 2 calls counted, 0 over, 0 to count by hand, 0 the tool failed on")
                #expect(Repositories.said(lines["validate"]) == "green: valid")
                #expect(Repositories.said(lines["unused"]) == "green: 1 of 3 public names used by none of 1 dependents")
                let sha = try #require(fleet.heads["core"]).sha
                for kind in ["allocations", "validate", "unused"] {
                    #expect(Swift.String(lines[kind]?["sha"] ?? .null) == sha, "\(kind)")
                    #expect(Swift.String(lines[kind]?["owner"] ?? .null) == "rule-codes", "\(kind)")
                }
                #expect(Swift.String(lines["allocations"]?["measurement"]["machine"] ?? .null) == "machine")
                #expect(Swift.String(lines["validate"]?["measurement"]["key"] ?? .null).isEmpty == false)
                let root = "WORK/checkfleet/core"
                #expect(
                    fleet.asked == [
                        ["rule", "codes", "ci", "--", "package", "validate", "--repository", "rule-codes/core", "--root", root, root],
                        [
                            "rule", "codes", "allocations", "--count", "--json", "--build", "WORK/checkbuild", "--baselines", "WORK/baselines", "--parts", "4", "--keep", "WORK/parts/core",
                            "--repository", "rule-codes/core", root,
                        ],
                        ["rule", "codes", "unused", "--json", "--fleet", "WORK/userfleet", "--build", "WORK/checkbuild", root],
                        [
                            "WORK/census", "report", "--kind", "unused", "--repository", "rule-codes/core", "--run", "runs/1", "--platform", "linux",
                            "--out", "WORK/reports/unused/core.json", root, "WORK/checklogs/core.unused.jsonl", root,
                        ],
                    ]
                )
                let logs = ["allocations.jsonl", "allocations.txt", "validate.txt", "unused.jsonl", "unused.txt"].map { "checklogs/core.\($0)" }
                #expect(try logs.map(fleet.text) == [fleet.answers["allocations"]?.out, "a note\n", "valid\n", fleet.answers["unused"]?.out, ""])
                #expect(!fleet.holds("checklogs/core.unused.report.txt"))
                #expect(!fleet.holds("checkfleet/core"))
            }

            @Test(.hang)
            func `the inventory of the work goes to both commands, and its facts of the repository into the key of validate`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                let without = try await fleet.check()
                try fleet.write(#"{"placement":[{"repository":"rule-codes/core","class":"composition"}]}"#, at: "inventory.json")
                let with = try await fleet.check()
                #expect(fleet.asked.prefix(2).allSatisfy { $0.dropLast().suffix(2) == ["--inventory", "WORK/inventory.json"] })
                #expect(fleet.asked.count == 3)
                func check(_ lines: [Swift.String: JSON], _ kind: Swift.String) -> Swift.String { Swift.String(lines[kind]?["measurement"]["check"] ?? .null) }
                #expect(check(with, "allocations") == check(without, "allocations"))
                #expect(check(with, "validate").contains(" class:composition "))
                #expect(!check(without, "validate").contains("class:"))
            }

            @Test(.hang)
            func `a repository that is not for this platform is not counted, and is validated all the same`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                let lines = try await fleet.check(platforms: ["android"])
                #expect(Repositories.said(lines["allocations"]).hasPrefix("offplatform: its inventory row names platforms android, not "))
                #expect(Repositories.said(lines["validate"]) == "green: valid")
                #expect(fleet.asked.map { $0[2] } == ["ci", "unused"])
            }

            @Test(.hang)
            func `a package that takes a repository this runner cannot read is only validated`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.heads["core"] = .init(sha: try #require(fleet.heads["core"]).sha, isUnreadable: true)
                let lines = try await fleet.check()
                #expect(Repositories.said(lines["allocations"]) == "notrun: it takes a repository this runner cannot read")
                #expect(Repositories.said(lines["validate"]) == "green: valid")
                #expect(Repositories.said(lines["unused"]) == "notrun: it takes a repository this runner cannot read")
                #expect(fleet.asked.map { $0[2] } == ["ci"])
            }

            @Test(.hang, arguments: ["allocations", "unused", "report"])
            func `an allocation count that the shard's time stops is notrun, and a finished one stays when a later step is stopped`(_ stopped: Swift.String) async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.answers[stopped] = (124, "", "", true)
                let lines = try await fleet.check(census: true)
                let allocations = Repositories.said(lines["allocations"])
                #expect(stopped == "allocations" ? allocations == "notrun: \(Checks.cut)" : allocations.hasPrefix("green: "))
                #expect(Repositories.said(lines["unused"]) == "notrun: \(Checks.cut)")
                #expect(Repositories.said(lines["validate"]) == "green: valid")
                #expect(!fleet.holds("checkfleet/core"))
            }

            @Test(.hang, arguments: [true, false])
            func `the parts of a count are kept while the shard's time stops it, and removed when it ends`(stopped: Swift.Bool) async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                try Fleet.Application.Compose.make("\(fleet.work)/parts/core")
                try Fleet.Application.Compose.make("\(fleet.work)/parts/elsewhere")
                try fleet.write("{}", at: "parts/core/Core.json")
                try fleet.write("{}", at: "parts/elsewhere/Other.json")
                if stopped { fleet.answers["allocations"] = (124, "", "", true) }
                _ = try await fleet.check()
                #expect(fleet.holds("parts/core/Core.json") == stopped)
                #expect(!fleet.holds("parts/elsewhere"))
                #expect(try fleet.text("parts-names-2.txt") == "core\n")
            }

            @Test(.hang)
            func `a count that the shard's time stops names the targets it was at and those left`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                let counting = "counting Kit; left after them: Low, Bare"
                fleet.answers["allocations"] = (124, "", "rule codes allocations: counting Top\nrule codes allocations: \(counting)\nrule codes allocations: building\n", true)
                let lines = try await fleet.check()
                #expect(Repositories.said(lines["allocations"]) == "notrun: \(Checks.cut): \(counting)")
            }

            @Test(.hang)
            func `every repository of the shard is validated before any is counted`() async throws {
                let fleet = try await Repositories()
                defer { fleet.remove() }
                try await fleet.prepare("checks")
                try fleet.write(#"{"shards": [["core", "leaf"]]}"#, at: "checks.json")
                var asked: [Swift.String] = []
                try await Checks(work: fleet.work, rule: "rule").check { program, _, _ async throws(Fleet.Error) in
                    guard program.first == "rule" else { return (0, "Swift version 6.4\n", "", false) }
                    asked.append(program[2])
                    return program[2] == "ci" ? (0, "valid\n", "", false) : (124, "", "", true)
                }
                #expect(Swift.Array(asked.prefix(2)) == ["ci", "ci"])
                let lines = try fleet.text("validate-1.jsonl").split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                #expect(lines.map(Repositories.said) == ["green: valid", "green: valid"])
            }

            @Test(.hang, .bug("https://github.com/rule-codes/Issues/issues/442"))
            func `a slow repository leaves the others their share of the shard's time, and is counted again after them`() async throws {
                let fleet = try await Repositories()
                defer { fleet.remove() }
                try await fleet.prepare("checks")
                try fleet.write(#"{"shards": [["core", "leaf"]]}"#, at: "checks.json")
                let started = Swift.ContinuousClock.now
                var counted: [(name: Swift.String, end: Swift.ContinuousClock.Instant)] = []
                try await Checks(work: fleet.work, rule: "rule", deadline: 18000).check { program, directory, end async throws(Fleet.Error) in
                    guard program.first == "rule" else { return (0, "Swift version 6.4\n", "", false) }
                    guard program[2] == "allocations" else { return (0, program[2] == "ci" ? "valid\n" : "", "", false) }
                    counted.append((Swift.String((directory ?? "").split(separator: "/").last ?? ""), end))
                    return counted.count == 1 ? (124, "", "", true) : (0, #"{"package":"core","state":"green","counted":2,"over":0}"#, "", false)
                }
                #expect(counted.map(\.name) == ["core", "leaf", "core"])
                let half = started + .seconds(9060)
                #expect(counted.map { $0.end < half } == [true, false, false])
                let lines = try fleet.text("allocations-1.jsonl").split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                #expect(lines.map { Swift.String($0["name"]) } == ["leaf", "core"])
                #expect(lines.allSatisfy { Swift.String($0["state"]) == "green" })
            }

            @Test(.hang)
            func `a validate that the shard's time stops is notrun`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.answers["ci"] = (124, "", "", true)
                let lines = try await fleet.check()
                #expect(Repositories.said(lines["validate"]) == "notrun: \(Checks.cut)")
            }

            @Test(.hang)
            func `what census says when it writes no record, and each dependent that is not fetched, is kept in a log`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.answers["report"] = (1, "", "no record\n", false)
                fleet.heads["app"] = .init(sha: try #require(fleet.heads["app"]).sha, owner: Self.owner)
                let lines = try await fleet.check(census: true)
                #expect(Repositories.said(lines["unused"]) == "green: 1 of 3 public names used by none of 1 dependents; 1 dependents not fetched")
                #expect(try fleet.text("checklogs/core.unused.report.txt") == "no record\n")
                #expect(try fleet.text("checklogs/core.unused.txt").hasPrefix("not fetched: app: "))
                fleet.answers["unused"] = (2, "", "no build\n", false)
                #expect(Repositories.said(try await fleet.check(census: true)["unused"]) == "notrun: no build")
                #expect(!fleet.asked.contains { $0[1] == "report" })
            }

            @Test(.hang)
            func `a repository or a dependency that cannot be fetched is notrun, and the reason is kept in a log`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                let heads = fleet.heads
                fleet.heads["leaf"] = .init(sha: try #require(heads["leaf"]).sha, owner: Self.owner)
                let below = try await fleet.check()
                #expect(["allocations", "unused"].map { Repositories.said(below[$0]) } == Swift.Array(repeating: "notrun: a dependency could not be fetched at the sweep's head", count: 2))
                #expect(Repositories.said(below["validate"]) == "green: valid")
                #expect(try fleet.text("checklogs/core.fetch.txt").contains("is no remote of leaf"))
                #expect(!fleet.holds("checkfleet/core"))
                fleet.heads = heads
                fleet.heads["core"] = .init(sha: try #require(heads["core"]).sha, owner: Self.owner)
                let own = try await fleet.check()
                #expect(own.values.map(Repositories.said) == Swift.Array(repeating: "notrun: not fetched", count: 3))
                #expect(try fleet.text("checklogs/core.fetch.txt").contains("is no remote of core"))
                #expect(fleet.asked.isEmpty)
            }

            @Test(.hang)
            func `a count in which a dependency resolved to another commit is notrun`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                let work = fleet.work
                fleet.effect = { name async throws(Fleet.Error) in
                    guard name == "allocations" || name == "build" else { return }
                    let checkouts = name == "build" ? "hiddenbuild/checkouts" : "checkbuild/allocations/.build/checkouts"
                    let made = try await Fleet.Application.Sweep.Lint.run([
                        "sh", "-c",
                        #"mkdir -p "$0" && cd "$0" && git init --quiet leaf && git -C leaf -c user.name=t -c user.email=t@example.invalid commit --quiet --allow-empty -m other"#,
                        "\(work)/\(checkouts)",
                    ])
                    #expect(made.code == 0, "\(made.err)")
                }
                let lines = try await fleet.check()
                #expect(Repositories.said(lines["allocations"]).hasPrefix("notrun: \(Checks.unpinned)leaf is at "))
                #expect(Repositories.said(lines["validate"]) == "green: valid")
                let counted = try await fleet.check(hidden: true)
                #expect(counted.values.allSatisfy { Repositories.said($0).hasPrefix("notrun: \(Checks.unpinned)leaf is at ") })
            }

            @Test(.hang)
            func `the hidden-dependency count, the secrets and the hop count run on one release build`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.answers["build"] = (0, "built\n", "warned\n", false)
                let lines = try await fleet.check(hidden: true)
                #expect(try fleet.text("checklogs/core.build.txt") == "built\nwarned\n")
                for kind in ["hidden", "hops", "secrets"] {
                    let check = Swift.String(lines[kind]?["measurement"]["check"] ?? .null)
                    #expect(check.contains(" \(kind):"), "\(kind)")
                }
                #expect(Repositories.said(lines["hidden"]) == "green: 0 of 4 functions read state they are not given, 1 could not be followed")
                #expect(Repositories.said(lines["secrets"]) == "green: 2 functions take a secret: 0 steps depend on it, 1 unknown")
                #expect(Repositories.said(lines["hops"]) == "green: 2 of 4 functions can change executor")
                #expect(["hidden", "hops"].map { Swift.String(lines[$0]?["key"] ?? .null) } == ["one", "one"])
                #expect(lines.values.allSatisfy { !Swift.String($0["measurement"]["key"]).isEmpty })
                let root = "WORK/checkfleet/core"
                #expect(
                    fleet.asked == [
                        ["swift", "build", "-c", "release", "--build-path", "WORK/hiddenbuild", root],
                        ["rule", "codes", "hidden", "--json", "--build", "WORK/hiddenbuild", root],
                        ["rule", "codes", "hops", "--json", "--build", "WORK/hiddenbuild", root],
                        ["rule", "codes", "secrets", "--json", "--build", "WORK/hiddenbuild", root],
                    ]
                )
                for kind in ["hidden", "secrets", "hops"] { #expect(try fleet.text("checklogs/core.\(kind).txt") == fleet.answers[kind]?.out) }
                #expect(!fleet.holds("checkfleet/core"))
            }

            @Test(
                .hang,
                arguments: [
                    ("build", 1, false, "notrun: not built in release", "notrun: not built in release"),
                    ("build", 124, true, "notrun: \(Checks.cut)", "notrun: \(Checks.cut)"),
                    ("hidden", 124, true, "notrun: \(Checks.cut)", "green: 2 of 4 functions can change executor"),
                    ("hidden", 2, false, "notrun: rule codes hidden --json ended with 2", "green: 2 of 4 functions can change executor"),
                ]
            )
            func `a build or a count that fails or is stopped is said in the lines it was for`(
                _ name: Swift.String,
                _ code: Swift.Int,
                _ late: Swift.Bool,
                _ hidden: Swift.String,
                _ hops: Swift.String
            ) async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.answers[name] = (code, "", "", late)
                let lines = try await fleet.check(hidden: true)
                #expect(Repositories.said(lines["hidden"]) == hidden)
                #expect(Repositories.said(lines["hops"]) == hops)
                #expect(fleet.asked.contains { $0[2] == "secrets" } == (name == "hidden"))
            }

            @Test(.hang)
            func `a package of which only the libraries compile is counted on them, and its lines say so with the first error`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.answers["build"] = (1, "", "warned\n/w/checkfleet/core/Sources/Benchmarks/B.swift:3:18: error: module 'Core' was not compiled for testing\n", false)
                fleet.answers["product"] = (0, "built\n", "", false)
                let lines = try await fleet.check(hidden: true)
                let note = "of its library products alone, as the whole package is not built in release: "
                #expect(Repositories.said(lines["hops"]).hasPrefix("green: 2 of 4 functions can change executor; \(note)"))
                for kind in ["hidden", "hops"] {
                    let said = Repositories.said(lines[kind])
                    #expect(said.hasPrefix("green: "), "\(kind)")
                    #expect(said.contains(note), "\(kind)")
                    #expect(said.hasSuffix("B.swift:3:18: error: module 'Core' was not compiled for testing"), "\(kind)")
                }
                let build = ["swift", "build", "-c", "release", "--build-path", "WORK/hiddenbuild"]
                #expect(fleet.asked.prefix(2) == [build + ["WORK/checkfleet/core"], build + ["--product", "core_module", "WORK/checkfleet/core"]])
                #expect(try fleet.text("checklogs/core.build.txt").hasSuffix("for testing\nbuilt\n"))
            }

            @Test(.hang)
            func `a build that fails on the dependencies resolved for the package before it is made again without them`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                try Fleet.Application.Compose.make("\(fleet.work)/hiddenbuild/checkouts/leaf")
                try Fleet.Application.Compose.make("\(fleet.work)/hiddenbuild/out")
                try fleet.write("{}", at: "hiddenbuild/workspace-state.json")
                fleet.answers["build"] = (1, "error: Traits [A] have been enabled on package 'leaf' that declares no traits.\n", "", false)
                fleet.answers["clean build"] = (0, "built\n", "", false)
                let lines = try await fleet.check(hidden: true)
                #expect(Repositories.said(lines["hops"]) == "green: 2 of 4 functions can change executor")
                #expect(fleet.asked.filter { $0[1] == "build" }.count == 2)
                #expect(try fleet.text("checklogs/core.build.txt") == "built\n")
                #expect(!fleet.holds("hiddenbuild/checkouts"))
                #expect(fleet.holds("hiddenbuild/out"))
            }

            @Test(.hang, arguments: [(1, false, "core/A.swift:1:2: error: no"), (124, true, Checks.cut)])
            func `a library that does not compile, or that the time stops, leaves the package uncounted`(
                _ code: Swift.Int,
                _ late: Swift.Bool,
                _ said: Swift.String
            ) async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.answers["build"] = (1, "core/A.swift:1:2: error: no\n", "", false)
                fleet.answers["product"] = (code, "", "", late)
                let lines = try await fleet.check(hidden: true)
                let detail = late ? said : "not built in release: \(said)"
                for kind in ["hidden", "hops"] { #expect(Repositories.said(lines[kind]) == "notrun: \(detail)", "\(kind)") }
                #expect(!fleet.asked.contains { $0[2] == "hops" })
            }

            @Test(.hang)
            func `secrets that the time stops, an unreadable repository and one not fetched are notrun in the counts`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.answers["secrets"] = (124, "", "", true)
                #expect(Repositories.said(try await fleet.check(hidden: true)["secrets"]) == "notrun: \(Checks.cut)")
                let sha = try #require(fleet.heads["core"]).sha
                fleet.heads["core"] = .init(sha: sha, isUnreadable: true)
                #expect(try await fleet.check(hidden: true).values.allSatisfy { Repositories.said($0) == "notrun: it takes a repository this runner cannot read" })
                fleet.heads["core"] = .init(sha: sha, owner: Self.owner)
                #expect(try await fleet.check(hidden: true).values.allSatisfy { Repositories.said($0) == "notrun: not fetched" })
                #expect(try fleet.text("checklogs/core.fetch.txt").contains("is no remote of core"))
                #expect(fleet.asked.isEmpty)
            }

            @Test(.hang)
            func `a line that a frozen list keeps is used again, and a list without what the count is made with counts nothing`() async throws {
                let measuring = ["benchmark", "kernel"]
                var fleet = try await Repositories(with: measuring)
                defer { fleet.remove() }
                try fleet.list(["app", "core", "leaf"] + measuring)
                let first = try await fleet.check()
                #expect(Repositories.said(first["allocations"]).hasPrefix("green: 2 calls counted"))
                #expect(Repositories.said(first["unused"]) == "notrun: a sweep of a list reads no unused name")
                let baselines = try #require(fleet.asked.first { $0.contains("--baselines") }.flatMap { asked in asked.firstIndex(of: "--baselines").map { asked[$0 + 1] } })
                #expect(baselines.hasPrefix("WORK/baselines-"))
                let counted = try await fleet.check(hidden: true)
                for (kind, id) in [("allocations", "checks"), ("validate", "checks"), ("hidden", "hidden"), ("hops", "hidden"), ("secrets", "hidden")] {
                    try fleet.write(try fleet.text("keyed-\(kind)--\(id)-2.jsonl"), at: "listed-\(kind).jsonl")
                }
                let note = ": nothing it was measured on has changed)"
                let again = try await fleet.check()
                #expect(fleet.asked.isEmpty)
                for kind in ["allocations", "validate"] {
                    #expect(Repositories.said(again[kind]).hasPrefix(Repositories.said(first[kind]) + " (reused from "))
                    #expect(Repositories.said(again[kind]).hasSuffix(note))
                }
                func state(_ reasons: Swift.String) throws {
                    try fleet.write(#"{"repositories":[{"repository":"rule-codes/core","known":true,"reasons":[\#(reasons)]}]}"#, at: "reasons.json")
                }
                func reason(_ claim: Swift.String) -> Swift.String { #"{"place":"p","digest":"a","claim":"\#(claim)","reason":"r","job":1}"# }
                try state(reason("safe"))
                _ = try await fleet.check()
                #expect(fleet.asked.isEmpty)
                try state(reason("uncounted"))
                _ = try await fleet.check()
                let counting = try #require(fleet.asked.first { $0.contains("allocations") })
                #expect(counting.suffix(5) == ["--repository", "rule-codes/core", "--reasons", "WORK/reasons.json", "WORK/checkfleet/core"])
                Fleet.Application.Sweep.remove("\(fleet.work)/reasons.json")
                let recounted = try await fleet.check(hidden: true)
                #expect(fleet.asked.isEmpty)
                for kind in ["hidden", "hops", "secrets"] {
                    #expect(Repositories.said(recounted[kind]).hasPrefix(Repositories.said(counted[kind]) + " (reused from "))
                }
                for kind in ["hidden", "hops"] { #expect(Swift.String(recounted[kind]?["key"] ?? .null) == "one") }
                #expect(try fleet.text("keyed-hops--hidden-2.jsonl").split(separator: "\n").count == 2)

                fleet.heads["benchmark"] = nil
                for kind in ["allocations", "validate"] { try fleet.write("", at: "listed-\(kind).jsonl") }
                try fleet.list(["app", "core", "leaf", "kernel"])
                let absent = try await fleet.check()
                #expect(Repositories.said(absent["allocations"]) == "notrun: the list does not hold benchmark, which the count is made with")
                #expect(fleet.asked.isEmpty)
            }

            @Test func `the command takes its shard, its work and the programs it runs`() throws {
                let words = ["2", "--work", "w", "--rule", "r", "--census", "c", "--run", "u", "--deadline", "9", "--image", "m", "--hidden"]
                let checks = try Command.parse(Checks.self, from: words, initial: .init())
                #expect([checks.shard, checks.deadline] == [2, 9])
                #expect([checks.work, checks.rule, checks.census, checks.run, checks.image] == ["w", "r", "c", "u", "m"])
                #expect(checks.hidden)
                #expect(Checks.configuration.name == "checks")
            }

            @Test(.hang)
            func `a count reads the release form with its dependencies pinned, and validate the checkout as it was fetched`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                let root = "\(fleet.work)/checkfleet/core"
                var states: [Swift.String: (pinned: Swift.Bool, released: Swift.Bool, head: Swift.String)] = [:]
                fleet.effect = { name async throws(Fleet.Error) in
                    let head = try await Fleet.Application.Sweep.Lint.run(["git", "-C", root, "rev-parse", "HEAD"]).out
                    let manifest = try Fleet::Fleet.Composition.text(at: File.Path("\(root)/Package.swift"))
                    states[name] = (
                        File.System.Stat.exists(at: File.Path("\(root)/\(Fleet.Application.Sweep.Pinned.file)")), manifest.contains(".upToNextMinor("),
                        Swift.String(head.prefix { !$0.isWhitespace })
                    )
                }
                let sha = try #require(fleet.heads["core"]).sha
                _ = try await fleet.check()
                let counted = try #require(states["allocations"])
                #expect(counted.pinned && counted.released && counted.head != sha)
                let validated = try #require(states["ci"])
                #expect(!validated.pinned && !validated.released && validated.head == sha)
                _ = try await fleet.check(hidden: true)
                let built = try #require(states["build"])
                #expect(built.pinned && built.released && built.head != sha)
            }

            @Test(.hang)
            func `a repository that is not there yet is fetched from GitHub`() async throws {
                await #expect(processExitsWith: .success) {
                    try await Fleet.Instance.$current.withValue(.tested) {
                        var fleet = try await Repositories()
                        defer { fleet.remove() }
                        try Scene.redirect("\(fleet.work)/origin/")
                        fleet.isFetched = false
                        for (hidden, kind) in [(false, "allocations"), (true, "hops")] {
                            let said = Repositories.said(try await fleet.check(hidden: hidden)[kind])
                            let log = fleet.holds("checklogs/core.fetch.txt") ? try fleet.text("checklogs/core.fetch.txt") : ""
                            #expect(said.hasPrefix("green: "), "\(said) \(log)")
                        }
                    }
                }
            }

            @Test(.hang)
            func `each repository and the shard are told in the output`() async throws {
                let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                    try await Fleet.Instance.$current.withValue(.tested) {
                        let measuring = ["benchmark", "kernel"]
                        var fleet = try await Repositories(with: measuring)
                        defer { fleet.remove() }
                        _ = try await fleet.check()
                        _ = try await fleet.check(hidden: true)
                        _ = try await fleet.check(deadline: 0)
                        fleet.answers["ci"] = (124, "", "", true)
                        _ = try await fleet.check()
                        fleet.answers["ci"] = (0, "valid\n", "", false)
                        try fleet.list(["app", "core", "leaf"] + measuring)
                        _ = try await fleet.check()
                        for kind in ["allocations", "validate"] { try fleet.write(try fleet.text("keyed-\(kind)--checks-2.jsonl"), at: "listed-\(kind).jsonl") }
                        _ = try await fleet.check()
                    }
                }
                let out = Swift.String(decoding: try #require(result).standardOutputContent, as: UTF8.self)
                let calls = "2 calls counted, 0 over, 0 to count by hand, 0 the tool failed on"
                let shard = "shard 2: 1 repositories in some s"
                #expect(
                    out.split(separator: "\n").map { Swift.String($0).replacing(/\ [0-9]+ s$/, with: " some s") } == [
                        "core: allocations green (\(calls)), validate green, unused green (1 of 3 public names used by none of 1 dependents), some s", shard,
                        "core: hidden green (0 of 4 functions read state they are not given, 1 could not be followed)",
                        "core: hops green (2 of 4 functions can change executor)",
                        "core: secrets green (2 functions take a secret: 0 steps depend on it, 1 unknown)",
                        "core: \(Checks.late)", shard,
                        "core: allocations green (\(calls)), validate notrun, unused green (1 of 3 public names used by none of 1 dependents), some s", shard,
                        "core: allocations green (\(calls)), validate green, unused notrun (a sweep of a list reads no unused name), some s", shard,
                        "core: allocations and validate reused from ", shard,
                    ]
                )
            }

            @Test(.hang)
            func `a repository that the graph does not name is counted without a key`() async throws {
                let fleet = try await Repositories()
                defer { fleet.remove() }
                try await fleet.prepare("checks")
                try fleet.write("[]", at: "graph.json")
                try await Checks(shard: 2, work: fleet.work, rule: "rule").check { _, _, _ async throws(Fleet.Error) in (0, #"{"package":"core","state":"empty"}"#, "", false) }
                let line = try JSON.parse(try fleet.text("allocations-2.jsonl"))
                #expect(Repositories.said(line) == "empty: no public call")
                #expect(line["measurement"].isNull)
            }

            @Test(.hang)
            func `a shard without repositories writes empty counts`() async throws {
                let fleet = try await Repositories()
                defer { fleet.remove() }
                try await fleet.prepare("hidden")
                var checks = Checks(shard: 1, work: fleet.work, hidden: true)
                try await checks.run()
                #expect(try ["hidden-1.jsonl", "hops-1.jsonl", "secrets-1.jsonl"].map(fleet.text) == ["", "", ""])
            }

            static let listed = #"{"repositories":[{"repository":"rule-codes/core","known":true,"reasons":[]}]}"#

            static func safe(in name: Swift.String, _ digest: Swift.String) -> Swift.String {
                #"{"repositories":[{"repository":"rule-codes/\#(name)","known":true,"reasons":[{"place":"p","digest":"\#(digest)","claim":"safe","reason":"r","job":1}]}]}"#
            }

            @Test(.hang)
            func `the places are read with the sweep's reasons, waivers from the checkout as it was fetched, and given to census`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                try fleet.write(Self.listed, at: "reasons.json")
                var pinned: [Swift.String: Swift.Bool] = [:]
                let file = "\(fleet.work)/checkfleet/core/\(Fleet.Application.Sweep.Pinned.file)"
                fleet.effect = { name async throws(Fleet.Error) in pinned[name] = File.System.Stat.exists(at: try Fleet.Application.Compose.path(file)) }
                let lines = try await fleet.check(places: true, census: true)
                #expect(Repositories.said(lines["traps"]) == "red: 1 of 1 places left (1 finding), 0 reasons that count: Sources/A.swift:4")
                #expect(Repositories.said(lines["waivers"]) == "green: 0 of 0 places left, 0 reasons that count")
                #expect(pinned["waivers"] == false && pinned["traps"] == true)
                let root = "WORK/checkfleet/core"
                let reasons = ["--repository", "rule-codes/core", "--reasons", "WORK/reasons.json", root]
                func report(_ kind: Swift.String) -> [Swift.String] {
                    [
                        "WORK/census", "report", "--kind", kind, "--repository", "rule-codes/core", "--run", "runs/1", "--platform", "linux",
                        "--out", "WORK/reports/\(kind)/core.json", root, "WORK/checklogs/core.\(kind).jsonl", root,
                    ]
                }
                #expect(
                    fleet.asked == [
                        ["rule", "codes", "waivers", "--json"] + reasons, report("waivers"),
                        ["rule", "codes", "traps", "--json", "--build", "WORK/placebuild"] + reasons, report("traps"),
                    ]
                )
                #expect(!fleet.holds("checkfleet/core"))
            }

            @Test(.hang)
            func `a safe reason of a package beneath moves the key of traps, and no reason moves that of waivers`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                func keys(_ reasons: Swift.String) async throws -> (traps: Swift.String, waivers: Swift.String) {
                    try fleet.write(reasons, at: "reasons.json")
                    let lines = try await fleet.check(places: true)
                    return (Swift.String(lines["traps"]?["measurement"]["key"] ?? .null), Swift.String(lines["waivers"]?["measurement"]["key"] ?? .null))
                }
                let bare = try await keys(Self.listed)
                let below = try await keys(Self.safe(in: "leaf", "1"))
                let changed = try await keys(Self.safe(in: "leaf", "2"))
                let above = try await keys(Self.safe(in: "app", "1"))
                let own = try await keys(Self.safe(in: "core", "1"))
                #expect(Swift.Set([bare.traps, below.traps, changed.traps, own.traps]).count == 4)
                #expect(above.traps == bare.traps)
                #expect(Swift.Set([bare, below, changed, above, own].map(\.waivers)).count == 1)
            }

            @Test(.hang)
            func `places that could not be measured are notrun and give census nothing`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                fleet.answers["traps"] = (2, "", "rule codes traps: the package does not build\n", false)
                fleet.answers["waivers"] = (124, "", "", true)
                let lines = try await fleet.check(places: true, census: true)
                #expect(Repositories.said(lines["traps"]) == "notrun: rule codes traps: the package does not build")
                #expect(Repositories.said(lines["waivers"]) == "notrun: \(Checks.cut)")
                #expect(!fleet.asked.contains { $0[1] == "report" })
                fleet.answers["traps"] = (124, "", "", true)
                #expect(Repositories.said(try await fleet.check(places: true)["traps"]) == "notrun: \(Checks.outlasted)")
                #expect(try await fleet.check(places: true, deadline: 0).values.allSatisfy { Repositories.said($0) == "notrun: \(Checks.late)" })
                let sha = try #require(fleet.heads["core"]).sha
                fleet.heads["core"] = .init(sha: sha, isUnreadable: true)
                #expect(try await fleet.check(places: true).values.allSatisfy { Repositories.said($0) == "notrun: it takes a repository this runner cannot read" })
                fleet.heads["core"] = .init(sha: sha, owner: Self.owner)
                #expect(try await fleet.check(places: true).values.allSatisfy { Repositories.said($0) == "notrun: not fetched" })
            }

            @Test(.hang)
            func `the places of a list are used again until a safe reason changes`() async throws {
                var fleet = try await Repositories()
                defer { fleet.remove() }
                try fleet.list(["app", "core", "leaf"])
                try fleet.write(Self.listed, at: "reasons.json")
                _ = try await fleet.check(places: true, census: true)
                #expect(!fleet.asked.contains { $0[1] == "report" })
                for kind in ["traps", "waivers"] { try fleet.write(try fleet.text("keyed-\(kind)--places-2.jsonl"), at: "listed-\(kind).jsonl") }
                #expect(Repositories.said(try await fleet.check(places: true)["traps"]).contains(" (reused from "))
                #expect(fleet.asked.isEmpty)
                try fleet.write(Self.safe(in: "leaf", "1"), at: "reasons.json")
                _ = try await fleet.check(places: true)
                #expect(fleet.asked.contains { $0[2] == "traps" })
            }

            @Test(.hang)
            func `places are owed until the state holds their code, and again when a safe reason beneath changes`() async throws {
                let fleet = try await Repositories()
                defer { fleet.remove() }
                try await fleet.prepare("places")
                func owed(_ state: JSON, _ reasons: Swift.String, only: [Swift.String] = []) async throws -> [Swift.String] {
                    try fleet.write(reasons, at: "reasons.json")
                    try fleet.write(state.serialize(), at: "last.json")
                    var choose = Fleet.Application.Sweep.Choose(work: fleet.work, only: only, unlinted: true, places: true)
                    try await choose.run()
                    return try JSON.parse(try fleet.text("places.json"))["shards"].array?.flatMap { $0.array?.map { Swift.String($0) } ?? [] }.sorted() ?? []
                }
                #expect(try await owed(.null, Self.listed) == ["app", "core", "leaf"])
                let measuring = Fleet.Application.Sweep.Measuring(
                    graph: Checks.nodes(of: try Fleet.Application.Sweep.graph("\(fleet.work)/graph.json")),
                    version: "swift version 6.4.4",
                    machine: "image"
                )
                var members: [(Swift.String, JSON)] = []
                for method in Checks.placed {
                    let held = ["app", "core", "leaf"].compactMap { name in
                        measuring.measurement(of: name, for: method, check: "k", roots: [], checkouts: "").map { (name, JSON.string("\($0.content) \($0.beneath)")) }
                    }
                    members.append((method.rawValue, .object(held)))
                }
                let state = JSON.object(members)
                #expect(try await owed(state, Self.listed).isEmpty)
                #expect(try await owed(state, Self.safe(in: "core", "1")) == ["app", "core"])
                #expect(try await owed(state, Self.listed, only: ["leaf"]) == ["leaf"])
            }

            @Test func `the first of two nodes of one name is the graph's`() {
                let graph = [("a", 1), ("b", 2), ("a", 3)].map { Fleet::Fleet.Composition.Plan.Node(name: $0, kind: nil, files: $1, dependencies: []) }
                #expect(Checks.nodes(of: graph).mapValues(\.files) == ["a": 1, "b": 2])
            }

            @Test(.hang, arguments: [false, true])
            func `a repository without a head is refused, and a shard file without shards holds none`(_ hidden: Swift.Bool) async throws {
                let kind = hidden ? "hidden" : "checks"
                var fleet = try await Repositories()
                defer { fleet.remove() }
                try await fleet.prepare(kind)
                try fleet.write(#"{"shards": [["core"]]}"#, at: "\(kind).json")
                try await Checks(work: fleet.work, hidden: hidden, deadline: 0).check()
                if hidden { #expect(Swift.String(try JSON.parse(try fleet.text("hops-1.jsonl"))["key"]).isEmpty) }
                fleet.heads["core"] = nil
                try fleet.write("[]", at: "heads.json")
                let headless = await #expect(throws: Fleet.Error.self) { try await Checks(work: fleet.work, hidden: hidden, deadline: 0).check() }
                #expect(headless == .configuration("heads.json gives no commit of core"))
                try fleet.write("{}", at: "\(kind).json")
                let shardless = await #expect(throws: Fleet.Error.self) { try await Checks(work: fleet.work, hidden: hidden).check() }
                #expect(shardless == .configuration("\(kind).json has no shard 1"))
            }

            @Test(.hang, arguments: [0, 3])
            func `a shard that the work does not hold is refused`(_ shard: Swift.Int) async throws {
                let fleet = try await Repositories()
                defer { fleet.remove() }
                try await fleet.prepare("checks")
                let error = await #expect(throws: Fleet.Error.self) { try await Checks(shard: shard, work: fleet.work).check() }
                #expect(error == .configuration("checks.json has no shard \(shard)"))
            }

            @Test(.hang)
            func `the command ends with 2 and says why when the work cannot be read`() async throws {
                let result = await #expect(processExitsWith: .exitCode(2), observing: [\.standardErrorContent]) {
                    try await Fleet.Instance.$current.withValue(.tested) {
                        var checks = Checks(shard: 1, work: "/no such work")
                        try await checks.run()
                    }
                }
                let said = Swift.String(decoding: try #require(result).standardErrorContent, as: UTF8.self)
                #expect(said.hasPrefix("rule codes sweep checks: "))
            }
        }
    #endif
#endif

#if Command && !os(Windows)
    extension Fleet.Application.Sweep.Checks.Test {
        @Test(.hang, .bug("https://github.com/rule-codes/Issues/issues/442"))
        func `a repository whose turn comes again after the time is spent is said to have been cut, in its line and in the output`() async throws {
            let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                try await Fleet.Instance.$current.withValue(.tested) {
                    let fleet = try await Repositories()
                    defer { fleet.remove() }
                    try await fleet.prepare("checks")
                    let spent = Mutex(false)
                    let started = Swift.ContinuousClock.now
                    try await Checks(shard: 2, work: fleet.work, rule: "rule", deadline: 100).check { program, _, _ async throws(Fleet.Error) in
                        guard program.first == "rule" else { return (0, "Swift version 6.4\n", "", false) }
                        if program[2] == "allocations" {
                            spent.withLock { $0 = true }
                            return (124, "", "", true)
                        }
                        return (0, "valid\n", "", false)
                    } now: {
                        spent.withLock { $0 } ? started + .seconds(101) : started
                    }
                    #expect(Repositories.said(try JSON.parse(try fleet.text("allocations-2.jsonl"))) == "notrun: \(Checks.cut)")
                }
            }
            let out = Swift.String(decoding: try #require(result).standardOutputContent, as: UTF8.self)
            #expect(out.split(separator: "\n").contains("core: \(Fleet.Application.Sweep.Checks.cut)"))
        }

        @Test(
            .hang,
            arguments: [
                "",
                "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"core\", targets: [.executableTarget(name: \"tool\")])\n",
            ]
        )
        func `a failed build of a package with no readable manifest, or no library product, stays the failure of that build`(manifest: Swift.String) async throws {
            var fleet = try await Repositories()
            defer { fleet.remove() }
            let file = "\(fleet.work)/checkfleet/core/Package.swift"
            fleet.answers["build"] = (1, "core/A.swift:1:2: error: no\n", "", false)
            fleet.effect = { name async throws(Fleet.Error) in
                guard name == "build" else { return }
                if manifest.isEmpty { Fleet.Application.Sweep.remove(file) } else { try Fleet.Application.Compose.write(manifest, at: file) }
            }
            let lines = try await fleet.check(hidden: true)
            for kind in ["hidden", "hops"] { #expect(Repositories.said(lines[kind]) == "notrun: not built in release: core/A.swift:1:2: error: no", "\(kind)") }
            #expect(!fleet.asked.contains { $0.contains("--product") })
        }
    }
#endif
