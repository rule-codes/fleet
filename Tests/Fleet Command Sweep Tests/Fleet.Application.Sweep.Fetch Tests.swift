#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Fetch {
        @Suite(.instance, .hang) struct Test {
            static func manifest(_ name: Swift.String, taking others: Swift.String...) -> Swift.String {
                let taken = others.map { ".package(url: \"https://github.com/\($0)\", branch: \"main\")" }.joined(separator: ", ")
                return "// swift-tools-version: 6.4\nimport PackageDescription\nlet package = Package(name: \"\(name)\", dependencies: [\(taken)])\n"
            }

            static func stage(_ packages: [Swift.String: Swift.String]) async throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                var heads: [Fleet.Application.Sweep.Heads.Entry] = []
                for (name, manifest) in packages {
                    try stage.write(manifest, to: "origin/rule-codes/\(name)/Package.swift")
                    heads.append(.init(name: name, owner: "rule-codes", sha: try await stage.repository("origin/rule-codes/\(name)")))
                }
                try stage.write(Fleet.Application.Sweep.Heads.text(heads), to: "work/heads.json")
                try stage.write(#"{"placement": [{"repository": "rule-codes/core", "class": "atom", "platforms": ["linux"], "embedded-target": "Core"}]}"#, to: "placement.json")
                try stage.write(#"{"entries": []}"#, to: "packages.json")
                try stage.write(#"{"roles": []}"#, to: "roles.json")
                try stage.tool(
                    "curl",
                    """
                    for last; do :; done
                    case "$last" in
                      *rule.codes/*) cat "\(stage.root)/${last##*/}";;
                      */old-*) printf 'page\\nhttps://github.com/rule-codes/core';;
                      */hidden) echo 'curl: (22) The requested URL returned error: 404' >&2; exit 22;;
                      */silent) ;;
                      *) echo 'curl: (3) no address' >&2; exit 3;;
                    esac
                    """
                )
                return stage
            }

            static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(["sweep", "fetch"] + options, exit: code, environment: stage.redirected)
            }

            @Test
            func `every repository of the heads is fetched, or those named, and one the heads do not hold is refused`() async throws {
                let stage = try await Self.stage(["app": Self.manifest("app"), "core": Self.manifest("core")])
                #expect(try await Self.run(stage, "app").out == "fetched 1 of 1 repositories\n")
                #expect(try !stage.exists("fleet/core"))
                let every = try await Self.run(stage)
                #expect(every.out == "fetched 2 of 2 repositories\n")
                #expect(try stage.text("fleet/core/Package.swift") == Self.manifest("core"))
                try stage.write("[]", to: "none.json")
                let none = try await Self.run(stage, "--heads", "none.json", "--into", "empty", "--graph", "none-graph.json")
                #expect(none.out == "fetched 0 of 0 repositories\ngraph of 0 repositories\n")
                #expect(try stage.exists("empty"))
                try stage.write("", to: "calls")
                #expect(try stage.calls.isEmpty)
                let refused = try await Self.run(stage, "app", "gone", "--graph", "graph.json", exit: 1)
                #expect(refused.err == "gone: the heads do not name it\n")
                #expect(refused.out == "fetched 1 of 2 repositories\n")
                #expect(try !stage.exists("graph.json"))
            }

            @Test
            func `the inventory, the roles and the graph are kept in their files`() async throws {
                let stage = try await Self.stage(["app": Self.manifest("app", taking: "rule-codes/core", "apple/swift-log"), "core": Self.manifest("core")])
                try stage.write("struct App {}\n", to: "origin/rule-codes/app/Sources/App/App.swift")
                let ended = try await Self.run(stage, "--inventory", "inventory.json", "--roles", "kept-roles.json", "--graph", "graph.json")
                #expect(ended.out == "fetched 2 of 2 repositories\ngraph of 2 repositories\n")
                #expect(try stage.text("inventory.json").contains("rule-codes/core"))
                #expect(try stage.text("kept-roles.json") == stage.text("roles.json"))
                let nodes = try #require(try JSON.parse(stage.text("graph.json")).array).map(Fleet.Composition.Plan.Node.init(json:))
                #expect(nodes.map(\.name) == ["app", "core"])
                #expect(nodes.map(\.dependencies) == [["core"], []])
                #expect(nodes.map(\.platforms) == [[], ["linux"]])
                #expect(nodes.map(\.target) == ["", "Core"])

                try stage.write("", to: "calls")
                _ = try await Self.run(stage, "--inventory", "again.json")
                #expect(try stage.text("again.json") == stage.text("inventory.json"))
                #expect(try stage.calls.allSatisfy { !$0.contains("roles.json") })
                try stage.write("", to: "calls")
                _ = try await Self.run(stage, "--roles", "again-roles.json")
                #expect(try stage.calls.count == 1)
            }

            @Test
            func `the reasons of every repository of the heads are asked for once and kept, and an answer that leaves one out is refused`() async throws {
                let stage = try await Self.stage(["app": Self.manifest("app"), "core": Self.manifest("core")])
                func row(_ name: Swift.String, _ known: Swift.Bool) -> Swift.String { #"{"repository":"rule-codes/\#(name)","known":\#(known),"reasons":[]}"# }
                try stage.write(#"{"repositories":[\#(row("app", false)),\#(row("core", true))]}"#, to: "statements")
                let ended = try await Self.run(stage, "--reasons", "work/reasons.json")
                #expect(ended.out == "fetched 2 of 2 repositories\nreasons of 2 repositories; rule.codes does not know rule-codes/app\n")
                #expect(try stage.text("work/reasons.json") == stage.text("statements"))
                #expect(try stage.calls.count == 1)
                try stage.write(#"{"repositories":[\#(row("core", true))]}"#, to: "statements")
                let lost = try await Self.run(stage, "--reasons", "again.json", exit: 2)
                #expect(lost.err.contains("the answer with the reasons leaves out rule-codes/app"))
                #expect(try !stage.exists("again.json"))
            }

            @Test
            func `a former name is written in the heads, and a taker of what GitHub does not show is marked and named`() async throws {
                let stage = try await Self.stage([
                    "app": Self.manifest("app", taking: "rule-codes/old-core", "rule-codes/old-seed"), "core": Self.manifest("core"),
                    "shy": Self.manifest("shy", taking: "rule-codes/hidden"), "above": Self.manifest("above", taking: "rule-codes/shy"),
                    "beside": Self.manifest("beside", taking: "rule-codes/shy"), "top": Self.manifest("top", taking: "rule-codes/above", "rule-codes/beside"),
                    "odd": Self.manifest("odd", taking: "rule-codes/silent", "rule-codes/lost"),
                ])
                let ended = try await Self.run(stage, "--graph", "graph.json")
                #expect(ended.out.contains("\nrule-codes/old-core is now rule-codes/core\nrule-codes/old-seed is now rule-codes/core\n"))
                #expect(ended.out.contains("\nnot measured here, for each takes \(Fleet.Sweep.Outage.unreadable): above, beside, shy, top\n"))
                #expect(ended.out.contains("::warning::a repository of the fleet that the heads do not hold is taken by odd\n"))
                #expect(ended.out.hasSuffix("\ngraph of 7 repositories\n"))
                let heads = try #require(try JSON.parse(stage.text("work/heads.json")).array)
                #expect(heads.filter { Swift.Bool($0["unreadable"]) == true }.map { Swift.String($0["name"]) }.sorted() == ["above", "beside", "shy", "top"])
                #expect(heads.filter { $0["former"].array != nil }.map { Swift.String($0["name"]) } == ["core"])
                let nodes = try #require(try JSON.parse(stage.text("graph.json")).array).map(Fleet.Composition.Plan.Node.init(json:))
                #expect(nodes.first { $0.name == "app" }?.dependencies == ["core"])
            }

            @Test
            func `a list that lacks a package one of its own takes is refused`() async throws {
                let stage = try await Self.stage(["app": Self.manifest("app", taking: "rule-codes/lost")])
                let sha = Swift.String(repeating: "a", count: 40)
                try stage.write(#"[{"name": "app", "sha": "\#(sha)", "role": "row"}]"#, to: "work/list.json")
                let refused = try await Self.run(stage, "--graph", "graph.json", exit: 2)
                #expect(refused.err.contains("the list does not hold every package of the fleet that its packages take: app takes rule-codes/lost"))
                #expect(try !stage.exists("graph.json"))
                try stage.write(Self.manifest("app"), to: "fleet/app/Package.swift")
                #expect(try await Self.run(stage, "--graph", "graph.json").out.hasSuffix("graph of 1 repositories\n"))
            }

            @Test
            func `a repository of a list that GitHub no longer shows is left out, and what takes it is not measured`() async throws {
                let stage = try await Self.stage(["app": Self.manifest("app", taking: "rule-codes/hidden"), "core": Self.manifest("core")])
                let held = try #require(try JSON.parse(stage.text("work/heads.json")).array)
                let gone = try JSON.parse(#"{"name": "hidden", "owner": "rule-codes", "sha": "none"}"#)
                try stage.write(JSON.array(held + [gone]).serialize(), to: "work/heads.json")
                let refused = try await Self.run(stage, "--graph", "graph.json", exit: 1)
                #expect(refused.err == "hidden: none is not the commit of hidden\n")
                #expect(try !stage.exists("graph.json"))
                let sha = Swift.String(repeating: "a", count: 40)
                let rows = ["app", "core", "hidden"].map { #"{"name": "\#($0)", "sha": "\#(sha)", "role": "row"}"# }
                try stage.write("[\(rows.joined(separator: ", "))]", to: "work/list.json")
                let ended = try await Self.run(stage, "--graph", "graph.json")
                #expect(ended.out.hasPrefix("fetched 2 of 3 repositories\nleft out of the list, for GitHub no longer shows it: hidden\n"))
                #expect(ended.out.contains("\nnot measured here, for each takes \(Fleet.Sweep.Outage.unreadable): app\n"))
                #expect(ended.out.hasSuffix("\ngraph of 2 repositories\n"))
                let heads = try #require(try JSON.parse(stage.text("work/heads.json")).array)
                #expect(heads.map { Swift.String($0["name"]) }.sorted() == ["app", "core"])
                #expect(heads.filter { Swift.Bool($0["unreadable"]) == true }.map { Swift.String($0["name"]) } == ["app"])
            }

            @Test
            func `only a repository that GitHub refuses is hidden`() async {
                let head = Fleet.Application.Sweep.Head(sha: "", owner: "o")
                let heads = ["private": head, "slow": head, "moved": head]
                let hidden = await Fleet.Application.Sweep.Fetch.hidden(among: ["private", "slow", "moved", "unnamed"], at: heads) { repository in
                    switch repository {
                    case "o/private": .refused
                    case "o/moved": .address("https://github.com/o/new")
                    default: .lost
                    }
                }
                #expect(hidden == ["private"])
            }

            @Test
            func `heads that are no list, and a head that is no object, are left as they are`() throws {
                let core = try #require(Fleet.Repository.Slug("rule-codes/core"))
                for text in ["{}", #"["core"]"#] {
                    let heads = try JSON.parse(text)
                    #expect(Fleet.Application.Sweep.Fetch.marking(heads, unreadable: ["core", ""]) == heads)
                    #expect(Fleet.Application.Sweep.Fetch.naming(heads, former: ["rule-codes/old": core]) == heads)
                }
            }

            @Test
            func `heads that cannot be read end with the status 2`() async throws {
                #expect(try await Self.run(try Fleet.Application.Stage(), exit: 2).err.hasPrefix("rule codes sweep fetch: "))
            }
        }
    }
#endif

#if Command && !os(Windows)
    extension Fleet.Application.Sweep.Fetch.Test {
        @Test func `heads that are no list are left as they are`() {
            let heads = JSON.object([("name", .string("a"))])
            #expect(Fleet.Application.Sweep.Fetch.leaving(["a"], outOf: heads).serialize() == heads.serialize())
        }
    }
#endif
