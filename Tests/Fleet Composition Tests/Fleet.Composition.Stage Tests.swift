#if Command
    import File_System
    import Package_Manager
    import Package_Manager_Model
    import Fleet
    import Testing

    @testable import Fleet_Composition

    extension `Fleet.Composition Tests` {
        @Suite struct Stage {}
    }

    extension `Fleet.Composition Tests`.Stage {
        static func chain(_ count: Swift.Int) throws -> Fleet.Composition {
            let names = (0..<count).map { "p\(1000 + count - $0)" }
            return try Fleet.Composition(
                names.enumerated().map { index, name in
                    .init(
                        name: .init(_unchecked: name),
                        checkout: File.Directory(File.Path("/checkouts/\(name)")),
                        entries: ["Package.swift", "Sources"],
                        manifest: .init(
                            name: .init(_unchecked: name),
                            toolsVersion: .init(major: 6, minor: 4, patch: 0),
                            dependencies: names.prefix(index).suffix(1).map { .init(source: .fileSystem(identity: .init($0), path: "/checkouts/\($0)")) },
                            targets: [.init(name: .init(_unchecked: "Target \(name)"), kind: .regular)]
                        )
                    )
                }
            )
        }

        @Test func `a composition of at most one stage's members is built at once`() throws {
            let composition = try Self.chain(Fleet.Composition.Stage.most)
            #expect(composition.stages.isEmpty)
            #expect(!composition.manifest(name: "fleet").contains("Composed Stage"))
        }

        @Test func `a larger one has a stage for each full number of members, dependencies first, and the last build has the rest`() throws {
            let most = Fleet.Composition.Stage.most
            let count = 2 * most + 1
            let composition = try Self.chain(count)
            let stages = composition.stages
            #expect(stages.map { "\($0.target)" } == ["Composed Stage 1", "Composed Stage 2"])
            #expect(stages.flatMap(\.members).map { "\($0.name)" } == (0..<2 * most).map { "p\(1000 + count - $0)" })
            let manifest = composition.manifest(name: "fleet")
            let product = "                .product(name: \"p\(1000 + count) (sources)\", package: \"p\(1000 + count)\"),\n"
            #expect(manifest.contains("            name: \"Composed Stage 1\",\n            dependencies: [\n" + product))
            #expect(manifest.contains("path: \"Sources/Composed Stage 2\""))
        }
    }
#endif
