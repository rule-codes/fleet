#if Command
    import Lint
    import Lint_Place
    import Lint_Rule_Test_Support
    import Testing

    @testable import Rule_Linter_Rule_SQL

    @Suite
    struct `Lint.SQL.Migration Tests` {
        @Suite struct Unit {}
    }

    extension `Lint.SQL.Migration Tests`.Unit {
        static let lock = """
            Census 6 3504c0dff5b86be3a94a0bfa2d0d692c6740dd94a9ff4208f85290e537359362
            Census 16 8872c23b59e8258fd01f460548dba12225de213d72889b0b54f22137df0f4bdc
            """

        @Test
        func `a migration the lock names is locked`() {
            #expect(Lint.SQL.Migration.isLocked("Sources/Census Schema/Census_Schema.Version6.swift", by: Self.lock))
            #expect(Lint.SQL.Migration.isLocked("Sources/Census Schema/Census_Schema.Version16.swift", by: Self.lock))
        }

        @Test
        func `a migration the lock does not name, and a file without a version, are not locked`() {
            #expect(!Lint.SQL.Migration.isLocked("Sources/Census Schema/Census_Schema.Version1.swift", by: Self.lock))
            #expect(!Lint.SQL.Migration.isLocked("Sources/Census Schema/Census_Schema.Version26.swift", by: Self.lock))
            #expect(!Lint.SQL.Migration.isLocked("Sources/Census Schema/Census_Schema.swift", by: Self.lock))
        }

        @Test
        func `a source that is not read from a package has no lock`() {
            let source = Lint.Source.parsed(from: "enum Version6 {}", file: "Sources/Census Schema/Census_Schema.Version6.swift")
            #expect(Lint.SQL.Migration.lock(beside: source) == nil)
        }

        @Test(arguments: [
            ("ALTER TABLE a ADD COLUMN b TEXT NOT NULL", true, true),
            ("ALTER TABLE a ADD COLUMN b TEXT NOT NULL ON CONFLICT REPLACE DEFAULT ''", false, true),
            ("ALTER TABLE a ADD COLUMN b TEXT NOT NULL DEFAULT ''", true, false),
            ("ALTER TABLE a ADD COLUMN b TEXT", false, false),
        ])
        func `a required column carries the clause that every engine of its schema can read`(
            statement: Swift::String,
            alone: Swift::Bool,
            both: Swift::Bool
        ) throws {
            let file = "Sources/Census Schema/V2.swift"
            let source = "let v2 = Version { db in try #sql(\"\(statement)\").execute(db) }"
            let server = "let package = Package(dependencies: [.package(url: \"https://github.com/rule-codes/postgresql\", branch: \"main\")])"
            for (manifest, isFound) in [("let package = Package(name: \"census-server\")", alone), (server, both)] {
                let fixture = try Lint.Source.Fixture(files: [
                    "Package.swift": "let package = Package(name: \"census\")", "census-server/Package.swift": manifest, file: source,
                ])
                let findings = Lint.Rule.`schema migration`.observe(fixture.parsed(file), .warning).findings
                #expect(findings.count == (isFound ? 1 : 0), "\(manifest)")
            }
        }
    }
#endif
