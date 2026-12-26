#if Command
    import Rule
    import Rule_Laws
    import Rule_Readme
    import Testing
    import Version

    @Suite
    struct `Rule.Readme.released Tests` {
        static let slug = Rule.Repository.Slug(owner: "rule-codes", name: "store")

        static let manifest = Rule.Readme.Manifest(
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
            Rule.Readme.render(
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

        static func released(_ text: Swift.String) throws(Rule.Error) -> Swift.String {
            try Rule.Readme.released(text, as: first, repository: slug, manifest: manifest)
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
            #expect(Rule.Readme.findings(existing: release, generated: release).isEmpty)
            #expect(!Rule.Readme.findings(existing: main, generated: release).isEmpty)
            #expect(!Rule.Readme.findings(existing: release, generated: main).isEmpty)
        }

        @Test
        func `install lines a person wrote have no release form`() {
            let written = Self.readme().replacing("- `.product(name: \"Store\", package: \"store\")`", with: "- Take Store.")
            #expect(throws: Rule.Error.self) { try Self.released(written) }
            #expect(throws: Rule.Error.self) { try Self.released("# store\n") }
        }

        @Test
        func `the project of a README takes its version, its products and the trait one of them needs`() throws {
            let step = try Rule.Readme.Step(readme: Self.readme(released: Self.first))
            #expect(step.takesVersion)
            #expect(
                Rule.Readme.Step.project(taking: [step]) == """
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
        func `a README whose line names main takes no version, and one without a line has no project`() throws {
            #expect(try !Rule.Readme.Step(readme: Self.readme()).takesVersion)
            #expect(throws: Rule.Error.self) { try Rule.Readme.Step(readme: "# store\n\n## Install\n\nTake it.\n") }
        }
    }
#endif
