#if Command
    import Fleet
    import Fleet_Source_Workspace
    import Git
    import Lint_Check
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Fleet.Source.Workspace.Nested Tests` {
        static let manifest = "// swift-tools-version: 6.4\nimport PackageDescription\n"

        static func subject(_ files: [(path: Swift.String, contents: Swift.String)], of identity: Swift.String = "rule-codes/example") throws -> Lint.Check.Subject {
            let folder = try Folder(Swift.Dictionary(files.map { ($0.path, $0.contents) }) { $1 })
            return try `Fleet.Source.Workspace Tests`.subject(folder, files.map(\.path), of: identity)
        }

        static func kept(_ nested: Swift.String, at folder: Swift.String, _ files: [Swift.String]) throws -> [Swift.String] {
            let subject = try subject(
                [("Package.swift", manifest), ("\(folder)/Package.swift", manifest + "let package = Package(name: \"nested\", targets: [\(nested)])\n")]
                    + files.map { ("\(folder)/\($0)", "enum Empty {}\n") }
            )
            return subject.paths(of: .swift).map { "\($0)" }.filter { $0 != "Package.swift" }
        }

        @Test func `a Package.swift that is no manifest is a source file`() throws {
            let subject = try Self.subject([
                ("Package.swift", Self.manifest), ("Sources/Package/Name.swift", "extension Package { public enum Name {} }\n"),
                ("Sources/Package/Package.swift", "public enum Package {}\n"), ("Tests/Fixtures/plain/Fixture.swift", "public enum Fixture {}\n"),
                ("Tests/Fixtures/plain/Package.swift", "// swift-tools-version: 6.3\n"),
            ])
            #expect(subject.artifacts.count == 5)
        }

        @Test func `a manifest in Tests takes only its own targets' files and its manifests, not a folder that begins alike`() throws {
            let subject = try Self.subject([
                ("Package.swift", Self.manifest), ("Package@swift-6.4.swift", Self.manifest), ("Sources/Owned.swift", "enum Owned {}\n"),
                ("Tests/Package.swift", Self.manifest + "let package = Package(name: \"testing\", targets: [.testTarget(name: \"Nested\", path: \"Nested\")])\n"),
                ("Tests/Package@swift-6.3.swift", Self.manifest), ("Tests/Nested/Nested.swift", "enum Nested {}\n"), ("Tests/Other/Other.swift", "enum Other {}\n"),
                ("TestsSibling/Owned.swift", "enum Sibling {}\n"),
            ])
            #expect(subject.paths(of: .swift) == ["Package.swift", "Package@swift-6.4.swift", "Sources/Owned.swift", "Tests/Other/Other.swift", "TestsSibling/Owned.swift"])
        }

        @Test func `a declared control stays the outer package's`() throws {
            let controls = [
                "Double Consume Output", "Escape Borrowed Output", "Mutate Backing With Live Output", "Mutate Cursor With Live Output", "Valid Borrowed Replay",
                "Valid Owned Replay",
            ].map { "Tests/Cursor Tests/Fixtures/\($0).swift" }
            let nested = "let package = Package(name: \"testing\", targets: [.testTarget(name: \"Integration\", path: \"Integration\")])\n"
            let subject = try Self.subject(
                [
                    ("Package.swift", Self.manifest), ("Tests/Package.swift", Self.manifest + nested), ("Tests/Allocations/Counted.swift", "enum Counted {}\n"),
                    ("Tests/Integration/Member.swift", "enum Member {}\n"), ("Tests/Cursor Tests/Cursor Tests.swift", "enum Outer {}\n"),
                ] + controls.map { ($0, "enum Control {}\n") },
                of: "rule-codes/cursor"
            )
            #expect(subject.governed.paths(of: .swift) == ["Package.swift", "Tests/Allocations/Counted.swift", "Tests/Cursor Tests/Cursor Tests.swift"])
            #expect(subject.artifacts.count == 3 + controls.count)
        }

        @Test func `a target without a path holds its standard folder, or the one above it when that is not there`() throws {
            let targets = ".target(name: \"Alone\"), .testTarget(name: \"Alone Tests\")"
            #expect(
                try Self.kept(targets, at: "Tests/Fixtures/Alone", ["Sources/Alone.swift", "Tests/Alone Tests/A.swift", "Tests/Loose.swift"]) == ["Tests/Fixtures/Alone/Tests/Loose.swift"]
            )
            #expect(try Self.kept(targets, at: "Tests/Fixtures/Alone", ["Sources/Alone/A.swift", "Sources/Loose.swift"]) == ["Tests/Fixtures/Alone/Sources/Loose.swift"])
        }

        @Test func `a target at the package's own folder holds all of it, and one outside it nothing`() throws {
            #expect(try Self.kept(".target(name: \"All\", path: \".\")", at: "Tests/All", ["A.swift", "B/B.swift"]).isEmpty)
            #expect(try Self.kept(".target(name: \"Out\", path: \"../Out\")", at: "Tests/In", ["A.swift"]) == ["Tests/In/A.swift"])
            #expect(try Self.kept(".target(name: \"A\\0\")", at: "Tests/In", ["A.swift"]) == ["Tests/In/A.swift"])
        }

        @Test func `beside the package's own folders, or with targets that cannot be read, a package holds its whole folder`() throws {
            #expect(try Self.kept(".target(name: \"App\")", at: "example-app", ["App/Main.swift"]).isEmpty)
            #expect(try Self.kept(".target(name: \"A\", dependencies: all)", at: "Tests/Made", ["A.swift"]).isEmpty)
        }
    }
#endif
