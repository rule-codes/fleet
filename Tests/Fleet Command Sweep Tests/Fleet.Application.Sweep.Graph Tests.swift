#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Graph {
        @Suite(.instance, .hang) struct Test {
            typealias Fetch = Fleet.Application.Sweep.Fetch.Test

            static func stage() throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.write(Fetch.manifest("app", taking: "rule-codes/core", "acme/tool", "apple/swift-log"), to: "fleet/app/Package.swift")
                try stage.write(Fetch.manifest("app", taking: "rule-works/shop"), to: "fleet/app/Package@swift-6.3.swift")
                try stage.write(Fetch.manifest("testing", taking: "rule-codes/bench"), to: "fleet/app/Tests/Package.swift")
                for file in ["Sources/App/A.swift", "Sources/App/B.swift", "Tests/App Tests/A.swift", "Sources/App/data.json"] { try stage.write("", to: "fleet/app/\(file)") }
                for name in ["core", "tool", "bench"] { try stage.write(Fetch.manifest(name), to: "fleet/\(name)/Package.swift") }
                try stage.write("", to: "fleet/notes/README.md")
                try stage.write(#"[{"name": "app", "sha": "1"}, {"name": "tool", "sha": "2", "owner": "acme"}]"#, to: "work/heads.json")
                try stage.write(#"{"placement": [{"repository": "acme/tool", "class": "standard"}, {"repository": "rule-codes/core", "class": "atom"}]}"#, to: "inventory.json")
                return stage
            }

            @Test
            func `the graph holds each package with its files and what it takes, in the organizations of the heads too`() async throws {
                let stage = try Self.stage()
                let ended = try await stage.run("sweep", "graph", "--inventory", "inventory.json")
                let nodes = try #require(try JSON.parse(ended.out).array).map(Fleet.Composition.Plan.Node.init(json:))
                #expect(nodes.map(\.name) == ["app", "bench", "core", "tool"])
                let app = try #require(nodes.first)
                #expect(app.dependencies.sorted() == ["core", "tool"])
                #expect(app.nested == ["bench"])
                #expect(app.outside.contains("rule-works/shop") && app.outside.contains("apple/swift-log"))
                #expect(app.files == 4)
                #expect(app.content.contains("1"))
                #expect(nodes.map(\.kind) == [nil, nil, .atom, .standard])
                try stage.write("[]", to: "other.json")
                let alone = try await stage.run("sweep", "graph", "--inventory", "inventory.json", "--heads", "other.json")
                #expect(try JSON.parse(alone.out).array?.first.map(Fleet.Composition.Plan.Node.init(json:))?.dependencies == ["core"])
            }

            @Test
            func `a fleet, heads or an inventory that cannot be read end with the status 2`() async throws {
                let stage = try Self.stage()
                try stage.tool("curl", "echo 'curl: (22) The requested URL returned error: 404' >&2; exit 22")
                #expect(try await stage.run("sweep", "graph", exit: 2).err.contains("cannot read rule.codes' inventory from "))
                #expect(try await stage.run("sweep", "graph", "--inventory", "inventory.json", "--fleet", "none", exit: 2).err.contains("cannot list none: "))
                #expect(try await stage.run("sweep", "graph", "--inventory", "none.json", exit: 2).err.hasPrefix("rule codes sweep graph: "))
            }

            @Test
            func `a package that cannot be read stops the graph`() async throws {
                let stage = try Self.stage()
                let sha = Swift.String(repeating: "a", count: 40)
                try stage.write(#"[{"name": "app", "sha": "\#(sha)"}]"#, to: "work/heads.json")
                #expect(try await stage.run("sweep", "graph", "--inventory", "inventory.json", exit: 2).err.contains("cannot read the content of "))
            }
        }
    }
#endif
