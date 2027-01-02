#if Manifest
    import File_System
    import Git
    import Fleet
    import Fleet_Checkout
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Manifest

    extension Fleet.Checkout {
        @Suite(.instance) struct Reading {
            struct Stand: ~Copyable {
                let top: File.Path

                init(_ manifests: [Swift.String: Swift.String], folders: [Swift.String] = []) throws {
                    let top = File.Path(stringLiteral: "/tmp/rule-manifest-\(Swift.UInt.random(in: 0...Swift.UInt.max))")
                    for folder in folders + manifests.keys.filter({ !$0.isEmpty }) {
                        try File.Directory(top / File.Path(stringLiteral: folder)).create.recursive()
                    }
                    try File.Directory(top).create.recursive()
                    for (folder, fixture) in manifests {
                        let directory = folder.isEmpty ? top : top / File.Path(stringLiteral: folder)
                        try File(directory / "Package.swift").write.atomic(contentsOf: try Self.fixture(fixture))
                    }
                    self.top = top
                }

                static func fixture(_ name: Swift.String) throws -> [Byte] {
                    var parts = #filePath.split(separator: "/", omittingEmptySubsequences: false)
                    parts.removeLast()
                    let path = parts.joined(separator: "/") + "/Fixtures/\(name).swift.fixture"
                    return try File(File.Path(stringLiteral: path)).read.bytes()
                }

                deinit {
                    do { try File.Directory(top).delete.recursive() } catch {}
                }

                func checkout(_ targets: [Swift.String], folder: Swift.String? = nil) -> Fleet.Checkout {
                    Fleet.Checkout(
                        reading: top,
                        repository: .init(owner: "rule-works", name: "noticeboard"),
                        folder: folder.flatMap { Git.Path(rawValue: $0) },
                        targets: targets,
                        kinds: [.source]
                    )
                }
            }

            static func noticeboard() throws -> Stand {
                try Stand(
                    ["": "noticeboard", "noticeboard-app": "noticeboard-app", "noticeboard-server": "noticeboard-server"],
                    folders: ["noticeboard-app/Noticeboard.xcodeproj"]
                )
            }

            @Test func `a store target of a product names sql itself, and its package has a store`() throws {
                let stand = try Self.noticeboard()
                let checkout = stand.checkout(["Noticeboard Store", "Noticeboard MCP", "Noticeboard Store Tests"])
                #expect(checkout.leaf == .root)
                #expect(!checkout.inferred)
                #expect(checkout.store)
                let facts = Swift.Dictionary(uniqueKeysWithValues: checkout.facts.map { ($0.name, $0) })
                #expect(facts["Noticeboard Store"]?.own == ["iso-9075-3", "sql"])
                #expect(facts["Noticeboard MCP"]?.own.contains("sql") == false)
                #expect(facts["Noticeboard MCP"]?.reach.contains("sql") == false)
                #expect(facts["Noticeboard Store"]?.tested == nil)
                #expect(facts["Noticeboard Store Tests"]?.tested == "Noticeboard Store")
            }

            @Test func `a test target comes with the facts of the target it tests`() throws {
                let stand = try Self.noticeboard()
                let checkout = stand.checkout(["Noticeboard Store Tests"])
                #expect(checkout.targets == ["Noticeboard Store Tests"])
                #expect(checkout.facts.map(\.name) == ["Noticeboard Store", "Noticeboard Store Tests"])
                #expect(checkout.facts.first?.own == ["iso-9075-3", "sql"])
            }

            @Test func `the app leaf of a product reaches the store through the root it names by path`() throws {
                let stand = try Self.noticeboard()
                let checkout = stand.checkout(["Noticeboard App"], folder: "noticeboard-app")
                #expect(checkout.leaf == .app)
                #expect(!checkout.inferred)
                #expect(checkout.store)
                let facts = try #require(checkout.facts.first)
                #expect(facts.own.contains("sqlite"))
                #expect(facts.own.contains("feature"))
                #expect(!facts.own.contains("sql"))
                #expect(facts.reach.contains("sql"))
            }

            @Test func `the server leaf of a product is another leaf`() throws {
                let stand = try Self.noticeboard()
                let checkout = stand.checkout(["Noticeboard Server"], folder: "noticeboard-server")
                #expect(checkout.leaf == .other)
                #expect(!checkout.inferred)
                #expect(checkout.store)
            }

            @Test func `an app folder without an Xcode project is an app leaf by its name, and says so`() throws {
                let stand = try Stand(["": "noticeboard", "noticeboard-app": "noticeboard-app"])
                let checkout = stand.checkout(["Noticeboard App"], folder: "noticeboard-app")
                #expect(checkout.leaf == .app)
                #expect(checkout.inferred)
                #expect(checkout.query.contains("&inferred=true"))
            }

            @Test func `a folder with no manifest states only what its name says`() throws {
                let stand = try Stand([:], folders: ["x-film", "x"])
                let film = stand.checkout(["X"], folder: "x-film")
                #expect(film.leaf == .film)
                #expect(film.inferred)
                #expect(film.facts.isEmpty)
                #expect(stand.checkout(["X"], folder: "x").leaf == nil)
                #expect(stand.checkout(["X"]).leaf == nil)
            }

            @Test(arguments: [
                ("array", "Array", "index"),
                ("sql", "SQL", "standard-library-extensions"),
                ("postgresql", "PostgreSQL", "sql"),
                ("pointfreeco-swift-dependencies", "Dependencies", "dependency"),
            ])
            func `a library or a fork states its own packages`(manifest: Swift.String, target: Swift.String, own: Swift.String) throws {
                let stand = try Stand(["": manifest])
                let checkout = stand.checkout([target])
                let facts = try #require(checkout.facts.first)
                #expect(checkout.leaf == .root)
                #expect(facts.own.contains(own), "\(facts.own)")
                #expect(checkout.store == (manifest == "postgresql"))
            }

            @Test func `a fork counts the edges that stand behind a trait`() throws {
                let stand = try Stand(["": "pointfreeco-swift-dependencies"])
                let facts = try #require(stand.checkout(["Dependencies"]).facts.first)
                #expect(facts.own.contains("pointfreeco-swift-clocks"))
                #expect(facts.own.contains("time"))
            }

            @Test func `the query of a read checkout reads back as the same checkout`() throws {
                let stand = try Self.noticeboard()
                let checkout = stand.checkout(["Noticeboard App", "Noticeboard App Tests"], folder: "noticeboard-app")
                #expect(try Fleet.Checkout(query: checkout.query) == checkout)
                #expect(try Fleet.Checkout(query: checkout.bare.query) == checkout.bare)
                #expect(checkout.bare.leaf == nil)
                #expect(!checkout.bare.query.contains("leaf="))
            }

            @Test func `a leaf that takes the film packages is a film, and one that takes neither is another leaf`() throws {
                let stand = try Stand([:], folders: ["a", "b", "c"])
                for (folder, package) in [("a", "film"), ("b", "motion"), ("c", "byte")] {
                    let text = """
                        let package = Package(name: "leaf", dependencies: [.package(path: "../none")], targets: [
                            .target(name: "Leaf", dependencies: [.product(name: "Leaf", package: "\(package)"), .product(name: "None", package: "none")])
                        ])
                        """
                    try File(stand.top / File.Path(stringLiteral: folder) / "Package.swift").write.atomic(text)
                    let checkout = stand.checkout(["Leaf"], folder: folder)
                    #expect(checkout.leaf == (package == "byte" ? .other : .film))
                    #expect(!checkout.inferred)
                    #expect(checkout.facts.first?.reach == [package, "none"])
                }
            }

            @Test func `a target reaches what its sibling takes, and what a package beside it takes, found by its name`() throws {
                let stand = try Stand([:], folders: ["low", "other"])
                let manifests = [
                    "": """
                    let package = Package(name: "top", dependencies: [.package(path: "other"), .package(name: "Lower", path: "low")], targets: [
                        .target(name: "Top", dependencies: ["Sibling"]),
                        .target(name: "Sibling", dependencies: [.product(name: "Low", package: "low"), .product(name: "Named", package: "lower")]),
                    ])
                    """,
                    "low/": """
                    let package = Package(name: "low", products: [.library(name: "Low", targets: ["Low"]), .library(name: "Named", targets: ["Named"])], targets: [
                        .target(name: "Low", dependencies: [.product(name: "Deep", package: "deep")]),
                        .target(name: "Named", dependencies: [.product(name: "Deeper", package: "deeper")]),
                    ])
                    """,
                    "other/": "let package = Package(name: \"other\")",
                ]
                for (folder, text) in manifests { try File(stand.top / File.Path(stringLiteral: "\(folder)Package.swift")).write.atomic(text) }
                #expect(stand.checkout(["Top"]).facts.first?.reach == ["deep", "deeper", "low", "lower"])
            }

            @Test func `a target the manifest does not name has no facts, and a folder that is not there no leaf`() throws {
                let stand = try Self.noticeboard()
                #expect(stand.checkout(["Absent"]).facts.isEmpty)
                #expect(stand.checkout(["Absent"], folder: "gone").leaf == nil)
            }

            @Test func `a test target tests the target it is named for, where that one is no test`() throws {
                let stand = try Stand([:])
                let text = """
                    let package = Package(name: "x", targets: [
                        .testTarget(name: "A Tests"), .testTarget(name: "A Tests Tests"), .target(name: "B"), .target(name: "B Tests"), .testTarget(name: "B Checks"),
                    ])
                    """
                try File(stand.top / "Package.swift").write.atomic(text)
                let checkout = stand.checkout(["A Tests", "A Tests Tests", "B Tests", "B Checks"])
                #expect(checkout.facts.map(\.tested) == [nil, nil, nil, nil])
            }
        }
    }
#endif
