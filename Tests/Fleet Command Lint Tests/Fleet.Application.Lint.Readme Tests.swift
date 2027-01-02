#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Lint.Readme {
        @Suite(.instance) struct Test {
            typealias Fixture = Fleet.Application.Lint.Comparison.Fixture

            static let generated = "# kit\n\nClass: atom.\n\n## Install\n\n- `.package(url: \"kit\", branch: \"main\")`\n"

            static func inventory(owner: Swift.String = "rule-codes", visibility: Swift.String = "public") -> Fleet.Inventory {
                .init(rows: [.init(repository: .init(owner: owner, name: "kit"), visibility: visibility)])
            }

            static func fixture(holding readme: Swift.String?) throws -> Fixture {
                let fixture = try Fixture()
                if let readme {
                    try Fixture.write(readme, to: "README.md", in: fixture.upstream)
                    try Fixture.commit("readme", at: fixture.upstream)
                    try Fixture.run(["pull", "--quiet"], at: fixture.checkout)
                }
                return fixture
            }

            static func measure(
                _ fixture: Fixture,
                fix: Swift.Bool = false,
                in inventory: Fleet.Inventory = Self.inventory()
            ) async throws -> Fleet.Application.Lint.Readme {
                let git = Git.Client()
                return try await Fleet.Application.Lint.Readme.measure(
                    at: fixture.checkout,
                    origin: .init(owner: "rule-codes", name: "kit"),
                    base: try Fleet.Application.Lint.Comparison(at: fixture.checkout, git: git).base,
                    fix: fix,
                    git: git
                ) { () async throws(Fleet.Error) in inventory }
            }

            static func readme(_ fixture: Fixture) throws -> Swift.String? {
                let path = try Fleet.Application.Compose.path("\(fixture.checkout)/README.md")
                return File(path).stat.isFile ? try Fleet.Application.Rename.text(at: path) : nil
            }

            @Test(.hang) func `a changed README is found, and fix puts back the file of origin main`() async throws {
                let fixture = try Self.fixture(holding: Self.generated)
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write("# kit\n\nMine.\n", to: "README.md", in: fixture.checkout)
                #expect(try await Self.measure(fixture).failing.count == 1)
                let fixed = try await Self.measure(fixture, fix: true)
                #expect(fixed.failing.isEmpty)
                #expect(fixed.said.count == 1)
                #expect(try Self.readme(fixture) == Self.generated)
            }

            @Test(.hang) func `a committed change stays an error until the restored file is committed`() async throws {
                let fixture = try Self.fixture(holding: Self.generated)
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write("# kit\n\nMine.\n", to: "README.md", in: fixture.checkout)
                try Fixture.commit("mine", at: fixture.checkout)
                #expect(try await Self.measure(fixture, fix: true).failing.first?.contains("not yet pushed") == true)
                try Fixture.commit("back", at: fixture.checkout)
                #expect(try await Self.measure(fixture).failing.isEmpty)
            }

            @Test(.hang) func `a README where origin main has none is removed`() async throws {
                let fixture = try Self.fixture(holding: nil)
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write(Self.generated, to: "README.md", in: fixture.checkout)
                #expect(try await Self.measure(fixture).failing.count == 1)
                #expect(try await Self.measure(fixture, fix: true).failing.isEmpty)
                #expect(try Self.readme(fixture) == nil)
            }

            @Test(.hang) func `a README the sweep does not write is not judged`() async throws {
                let fixture = try Self.fixture(holding: Self.generated)
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write("# kit\n\nMine.\n", to: "README.md", in: fixture.checkout)
                #expect(try await Self.measure(fixture, in: Self.inventory(visibility: "private")).failing.isEmpty)
                #expect(try await Self.measure(fixture, in: .init(rows: [])).failing.isEmpty)
            }

            @Test(.hang) func `a start section is a person's, and fix keeps it`() async throws {
                let fixture = try Self.fixture(holding: Self.generated)
                defer { try? fixture.root.delete.recursive() }
                let started = Self.generated + "\n## Start\n\nRun it.\n"
                try Fixture.write(started, to: "README.md", in: fixture.checkout)
                #expect(try await Self.measure(fixture).failing.isEmpty)
                try Fixture.write(started.replacing("# kit", with: "# other"), to: "README.md", in: fixture.checkout)
                #expect(try await Self.measure(fixture, fix: true).failing.isEmpty)
                #expect(try Self.readme(fixture) == started)
            }

            @Test(.hang) func `a README that origin main holds with a person's text is not judged`() async throws {
                let fixture = try Self.fixture(holding: "# kit\n\nWritten by hand.\n\n## Usage\n\nText.\n")
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write(Self.generated, to: "README.md", in: fixture.checkout)
                #expect(try await Self.measure(fixture).failing.isEmpty)
            }
        }
    }
#endif
