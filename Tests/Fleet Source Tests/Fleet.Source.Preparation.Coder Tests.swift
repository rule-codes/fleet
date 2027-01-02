#if Command
    import File_System
    import JSON
    import Fleet
    import Lint_Check
    import Lint_Check_Repair
    import Fleet_Test_Support
    import Testing
    import Version

    @testable import Fleet_Source

    @Suite(.instance) struct `Fleet.Source.Preparation.Coder Tests` {
        static func preparation() throws -> Fleet.Source.Preparation {
            Fleet.Source.Preparation(
                policyRevision: "source-enforcement-v3",
                binding: .package(.init(identity: "rule-codes/example@revision", digest: NIST.FIPS.`180`.SHA256.digest([]))),
                format: .init(executable: "/tools/swift-format", tool: .init("format-tool")),
                lint: .init(executable: "/tools/swiftlint", tool: .init(origin: .local, digest: .init("swiftlint-tool"))),
                linter: .init(executable: "/tools/swift-linter", tool: .init(origin: .local, digest: .init("linter-tool"))),
                directory: try File.Directory(validating: "/artifacts/.source"),
                profiles: [:],
                verifiedProfiles: []
            )
        }

        static func refusal(of field: Swift.String, _ value: JSON) throws -> Swift.String? {
            let written = try #require(Fleet.Source.Preparation.serialize(try preparation()).dictionary)
            let changed = JSON.object(written.keys.sorted().map { ($0, $0 == field ? value : written[$0] ?? value) })
            do throws(JSON.Error) {
                _ = try Fleet.Source.Preparation.deserialize(changed)
                return nil
            } catch {
                return "\(error)"
            }
        }

        @Test func `a preparation of another form is refused with what was expected`() throws {
            let tool = JSON.object([("origin", .object([("kind", .string("published"))])), ("digest", .string("d"))])
            #expect(try Self.refusal(of: "directory", .string("/other")) == nil)
            #expect(try Self.refusal(of: "schema", 6)?.contains("source preparation schema 7") == true)
            #expect(try Self.refusal(of: "directory", .string(""))?.contains("source preparation directory") == true)
            #expect(try Self.refusal(of: "linter", tool)?.contains("published or local source tool origin") == true)
            let binding = try #require(Fleet.Source.Preparation.serialize(try Self.preparation()).dictionary?["binding"]?.dictionary)
            let other = JSON.object([("kind", .string("other")), ("subject", binding["subject"] ?? .null)])
            #expect(try Self.refusal(of: "binding", other)?.contains("package source binding") == true)
        }

        @Test func `each coder states the shape of the object it writes`() {
            #expect(Self.names(Fleet.Source.Preparation.Binding.coder.shape) == ["kind", "subject"])
            #expect(Self.names(Fleet.Source.Preparation.Tool.coder.shape) == ["origin", "digest"])
            #expect(Self.names(Fleet.Source.Preparation.Tool.Origin.coder.shape) == ["kind", "asset"])
            #expect(
                Self.names(Fleet.Source.Preparation.coder.shape) == [
                    "schema", "policyRevision", "binding", "swiftFormatExecutable", "swiftFormatTool", "swiftFormatXcodeBuild",
                    "swiftLintExecutable", "swiftLint", "linterExecutable", "linter", "directory", "profiles", "verifiedProfiles",
                ]
            )
        }

        private static func names(_ shape: JSON.Shape) -> [Swift.String] {
            guard case .object(let members) = shape.unnamed else { return [] }
            return members.map(\.key)
        }

        @Test func `a file of the preparation stands in its directory, also under a folder`() throws {
            let preparation = try Self.preparation()
            #expect(preparation.location(of: ".swift-format").string == "/artifacts/.source/.swift-format")
            #expect(preparation.location(of: "profiles/rule.json").string == "/artifacts/.source/profiles/rule.json")
        }
    }
#endif
