#if Command
    import Fleet
    import Fleet_Laws
    import Fleet_Readme
    import Fleet_Test_Support
    import Testing
    import Version

    @Suite(.instance)
    struct `Fleet.Readme.released Tests` {
        static let slug = Fleet.Repository.Slug(owner: "rule-codes", name: "store")

        static let manifest = Fleet.Readme.Manifest(
            """
            let package = Package(
                name: "store",
                platforms: [.macOS("27.0"), .iOS(.v26)],
                products: [.library(name: "Store", targets: ["Store"]), .library(name: "Store SQL", targets: ["Store SQL"])],
                traits: [.trait(name: "SQL"), .default(enabledTraits: [])]
            )
            """
        )

        static let kept = "## Left out\n\n- `.package(url: \"https://github.com/rule-codes/store\", branch: \"main\")` in a file.\n"

        static func readme(released version: Version.Semantic? = nil) -> Swift.String {
            Fleet.Readme.render(
                repository: slug,
                row: nil,
                manifest: manifest,
                interface: nil,
                laws: .init(),
                existing: "# store\n\n\(kept)",
                released: version
            )
        }

        static let first = Version.Semantic(major: 0, minor: 1, patch: 0)

        static func released(_ text: Swift.String) throws(Fleet.Error) -> Swift.String {
            try Fleet.Readme.released(text, as: first, repository: slug, manifest: manifest)
        }

        @Test
        func `a release's README names the version, and nothing else in it differs from main's`() throws {
            let main = Self.readme().split(separator: "\n", omittingEmptySubsequences: false)
            let released = try Self.released(Self.readme()).split(separator: "\n", omittingEmptySubsequences: false)
            #expect(main.count == released.count)
            let differing = zip(main, released).filter { $0 != $1 }
            #expect(differing.map(\.0) == ["- `.package(url: \"https://github.com/rule-codes/store\", branch: \"main\")`"])
            #expect(differing.map(\.1) == ["- `.package(url: \"https://github.com/rule-codes/store\", .upToNextMinor(from: \"0.1.0\"))`"])
        }

        @Test
        func `the release form derived from main's README is the one the generator writes, once and twice`() throws {
            let once = try Self.released(Self.readme())
            #expect(once == Self.readme(released: Self.first))
            #expect(try Self.released(once) == once)
        }

        @Test
        func `the check refuses main's line in a release, and the version's line on main`() {
            let (main, release) = (Self.readme(), Self.readme(released: Self.first))
            #expect(Fleet.Readme.findings(existing: release, generated: release).isEmpty)
            #expect(!Fleet.Readme.findings(existing: main, generated: release).isEmpty)
            #expect(!Fleet.Readme.findings(existing: release, generated: main).isEmpty)
        }

        @Test
        func `main's README without a version names main, and one that shows an earlier version takes the release's`() throws {
            #expect(Self.readme().contains("branch: \"main\")`\n- `.product"))
            let later = Version.Semantic(major: 0, minor: 2, patch: 0)
            let shown = Self.readme(released: Self.first)
            #expect(try Fleet.Readme.released(shown, as: later, repository: Self.slug, manifest: Self.manifest) == Self.readme(released: later))
        }

        @Test
        func `an earlier version in a line a person changed has no release form`() {
            let changed = Self.readme(released: Self.first).replacing(".upToNextMinor(from: \"0.1.0\")", with: "exact: \"0.1.0\"")
            #expect(throws: Fleet.Error.self) { try Self.released(changed) }
        }

        @Test
        func `install lines a person wrote have no release form`() {
            let written = Self.readme().replacing("- `.product(name: \"Store\", package: \"store\")`", with: "- Take Store.")
            #expect(throws: Fleet.Error.self) { try Self.released(written) }
            #expect(throws: Fleet.Error.self) { try Self.released("# store\n") }
        }

        @Test(arguments: [
            "# store\n\n## Install\n", "# store\n\n## Install\n- a\n- b\n- c\n- d\n", readme().replacing("SQL\"]` on the `.package` line\n", with: "SQL\"]` on the `.package` line\n- One more.\n"),
        ])
        func `an install section with a line too few or too many has no release form`(_ text: Swift.String) {
            #expect(throws: Fleet.Error.configuration("the install lines of the README of rule-codes/store are not those `rule codes readme` writes")) {
                try Self.released(text)
            }
        }

        @Test
        func `the README of a package without a library is the same in a release`() throws {
            #expect(try Fleet.Readme.released("# tool\n", as: Self.first, repository: Self.slug, manifest: .init()) == "# tool\n")
        }

        @Test
        func `the project of a README takes its version, its products and the trait one of them needs`() throws {
            let step = try Fleet.Readme.Step(readme: Self.readme(released: Self.first))
            #expect(step.takesVersion)
            #expect(
                Fleet.Readme.Step.project(taking: [step]) == """
                    // swift-tools-version: 6.2
                    import PackageDescription

                    let package = Package(
                        name: "first",
                        platforms: [.macOS("27.0"), .iOS("26.0")],
                        dependencies: [
                            .package(url: "https://github.com/rule-codes/store", .upToNextMinor(from: "0.1.0"), traits: ["SQL"]),
                        ],
                        targets: [
                            .executableTarget(
                                name: "First",
                                dependencies: [
                                    .product(name: "Store", package: "store"),
                                    .product(name: "Store SQL", package: "store"),
                                ]
                            )
                        ]
                    )

                    """
            )
        }

        @Test
        func `a project without a platform states none, for SwiftPM refuses an empty list`() {
            let project = Fleet.Readme.Step.project(taking: [.absent(from: "store")])
            #expect(project.contains("    name: \"first\",\n    dependencies: ["))
            #expect(!project.contains("platforms"))
        }

        @Test
        func `a README whose line names main takes no version, and one without a line has no project`() throws {
            #expect(try !Fleet.Readme.Step(readme: Self.readme()).takesVersion)
            #expect(throws: Fleet.Error.self) { try Fleet.Readme.Step(readme: "# store\n\n## Install\n\nTake it.\n") }
        }
    }
#endif
