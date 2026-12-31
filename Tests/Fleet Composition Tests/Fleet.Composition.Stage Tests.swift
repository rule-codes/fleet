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
        static func chain(_ files: [Swift.Int], tested: Swift.Set<Swift.Int> = []) throws -> Fleet.Composition {
            let names = files.indices.map { "p\(1000 + files.count - $0)" }
            return try Fleet.Composition(
                names.enumerated().map { index, name in
                    var member = Fleet.Composition.Member(
                        name: .init(_unchecked: name),
                        checkout: File.Directory(File.Path("/checkouts/\(name)")),
                        entries: ["Package.swift", "Sources"],
                        manifest: .init(
                            name: .init(_unchecked: name),
                            toolsVersion: .init(major: 6, minor: 4, patch: 0),
                            dependencies: names.prefix(index).suffix(1).map { .init(source: .fileSystem(identity: .init($0), path: "/checkouts/\($0)")) },
                            targets: [.init(name: .init(_unchecked: "Target \(name)"), kind: .regular)]
                                + (tested.contains(index) ? [.init(name: .init(_unchecked: "\(name) Tests"), kind: .test)] : [])
                        )
                    )
                    member.files = files[index]
                    return member
                }
            )
        }

        @Test func `a composition of at most one stage's files is built at once`() throws {
            let composition = try Self.chain([Fleet.Composition.Stage.most - 1, 1])
            #expect(composition.stages.isEmpty)
            #expect(composition.heavy.isEmpty)
            #expect(!composition.manifest(name: "fleet").contains("Composed Stage"))
        }

        @Test func `a larger one has every package in a stage, dependencies first, and no stage of several has more files than the most`() throws {
            let most = Fleet.Composition.Stage.most
            let files = [1, most - 1, 1, most + 1, 0, 2]
            let composition = try Self.chain(files)
            let stages = composition.stages
            #expect(stages.map { "\($0.target)" } == ["Composed Stage 1", "Composed Stage 2", "Composed Stage 3", "Composed Stage 4"])
            #expect(stages.map { $0.members.map(\.files) } == [[1, most - 1], [1], [most + 1, 0], [2]])
            #expect(stages.flatMap(\.members).map { "\($0.name)" } == files.indices.map { "p\(1000 + files.count - $0)" })
            let manifest = composition.manifest(name: "fleet")
            let product = "                .product(name: \"p1006 (sources)\", package: \"p1006\"),\n"
            #expect(manifest.contains("            name: \"Composed Stage 1\",\n            dependencies: [\n" + product))
            #expect(manifest.contains("path: \"Sources/Composed Stage 4\""))
        }

        @Test func `a repository whose tests link more than three stages of files, its dependencies included, is linked by itself`() throws {
            let most = Fleet.Composition.Stage.most
            let composition = try Self.chain([most, most, most, 1, 1], tested: [0, 2, 3])
            #expect(Fleet.Composition.Stage.linked == 3 * most)
            #expect(composition.heavy.map { "\($0.suite)" } == ["p1002-composed"])
        }

        @Test func `the files of a member are those of its sources, not of its tests`() throws {
            try Fixture.folder(["p/Package.swift": "", "p/Sources/P/A.swift": "", "p/Sources/P/Below/B.swift": "", "p/Sources/P/C.md": "", "p/Tests/P Tests/D.swift": ""]) { root in
                let member = try Fixture.member(
                    "p",
                    at: "\(root)/p",
                    entries: ["Package.swift", "Sources", "Tests"],
                    .init(name: "p", toolsVersion: Fixture.tools, targets: [.init(name: "P", kind: .regular), .init(name: "P Tests", kind: .test)])
                )
                #expect(member.files == 2)
            }
        }
    }
#endif
