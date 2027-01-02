#if Command
    import Git
    import Fleet
    import Fleet_Repository_Policy
    import Fleet_Test_Support
    import Testing

    extension Fleet.Repository.Policy.Notices {
        @Suite(.instance)
        struct Test {
            static let tracked: [Git.Path] = ["NOTICE.md", "Sources/Core/Core.swift"]

            static func codes(
                _ name: Swift.String,
                source: Swift.String = "enum Core { static let rounds = 64 }",
                notice: Swift.String = "",
                tracked: [Git.Path] = Self.tracked
            ) -> [Swift.String] {
                Fleet.Repository.Policy.Notices.findings(in: tracked, repository: .init(owner: "rule-codes", name: name)) { path in
                    path.description == "NOTICE.md" ? notice : source
                }
                .map(\.code)
            }

            @Test(arguments: ["unicode-ucd", "ietf-rfc-9110", "w3c-svg", "whatwg-url", "ecma-262", "nist-fips-180"])
            func `a package of a body whose licence asks for a notice has none`(name: Swift.String) {
                #expect(Self.codes(name) == ["NOTICE-001"])
            }

            @Test
            func `a package that only forwards an old name holds nothing of its body and asks for none`() {
                let tracked: [Git.Path] = ["Sources/Core/Core.swift", "Sources/Core/exports.swift"]
                let found = Fleet.Repository.Policy.Notices.findings(
                    in: tracked,
                    repository: .init(owner: "rule-codes", name: "nist-fips-180-4")
                ) { path in
                    path.description == "Sources/Core/exports.swift"
                        ? "@_exported public import NIST_FIPS_180\n"
                        : "public import NIST_FIPS_180\n\nextension NIST.FIPS {\n    public typealias `180-4` = `180`\n}\n"
                }
                #expect(found.isEmpty)
            }

            @Test(arguments: [
                "public import W3C_XML\n\nextension W3C.XML {\n\n    public enum Schema {}\n}\n",
                "public enum Schema {\n}\n",
                "extension W3C {\n    public enum XML {\n        public enum Schema { }\n    }\n}\n",
            ])
            func `a package that only declares empty namespaces holds nothing of its body and asks for none`(source: Swift.String) {
                #expect(Self.codes("w3c-xml-schema", source: source).isEmpty)
            }

            @Test(arguments: [
                "public import NIST_FIPS_180\n\nextension NIST.FIPS {\n    public static let rounds = 64\n}\n",
                "extension NIST.FIPS: Sendable {\n}\n",
                "public enum Rounds {\n    case one\n}\n",
                "public enum Rounds { case one }\n",
                "public enum Rounds: Sendable {}\n",
            ])
            func `a package of the body that holds more than a forwarding asks for its notice`(source: Swift.String) {
                #expect(Self.codes("nist-fips-180", source: source) == ["NOTICE-001"])
            }

            @Test(arguments: [
                ("unicode-ucd", "Copyright © 1991-2026 Unicode, Inc."),
                ("ietf-rfc-9110", "Copyright (c) 2022 IETF Trust"),
                ("nist-fips-180", "National Institute of Standards and Technology"),
            ])
            func `a notice with the body's copyright line holds`(name: Swift.String, notice: Swift.String) {
                #expect(Self.codes(name, notice: notice).isEmpty)
            }

            @Test(arguments: ["ietf-rfc-3986", "ietf-rfc", "nist-fips", "nist-sp-800", "nist-publications", "iso-3166-1", "iana-time-zone", "unicode"])
            func `codes, registries, older RFCs and namespaces ask for none`(name: Swift.String) {
                #expect(Self.codes(name).isEmpty)
            }

            @Test(arguments: [7748, 8032, 8439, 9923])
            func `an RFC outside the IETF stream asks for none, by its package name or by a source that cites it`(number: Swift.Int) {
                #expect(Self.codes("ietf-rfc-\(number)").isEmpty)
                #expect(Self.codes("core", source: "// SOURCE: RFC \(number), section 5").isEmpty)
                #expect(Self.codes("core", source: "// SOURCE: RFC \(number) and RFC 9110") == ["NOTICE-001"])
            }

            @Test(arguments: [
                "// SOURCE: the Unicode Character Database 17.0.0 (Scripts.txt)",
                "// SOURCE: RFC 9110, the table of section 18",
                "// SOURCE: ISO 639-3, the code set of 15 October 2026",
            ])
            func `a source that names a body's material asks for its notice`(source: Swift.String) {
                #expect(Self.codes("core", source: source) == ["NOTICE-001"])
            }

            @Test(arguments: ["// SOURCE: RFC 3986, Appendix A", "// SOURCE: ISO 4217", "// SOURCE: ISO 639-2", "let unicode = 1"])
            func `a source that names free material asks for none`(source: Swift.String) {
                #expect(Self.codes("core", source: source).isEmpty)
            }

            @Test
            func `a font metrics file asks for Adobe's notice`() {
                let tracked: [Git.Path] = ["Sources/Core/Font.Helvetica.swift"]
                #expect(Self.codes("core", tracked: tracked) == ["NOTICE-001"])
            }

            @Test
            func `a nested package's material is held to the notice beside it or at the root`() {
                let tracked: [Git.Path] = ["NOTICE.md", "example/Package.swift", "example/Sources/Core/Font.Courier.swift"]
                #expect(Self.codes("core", notice: "Adobe", tracked: tracked).isEmpty)
                #expect(Self.codes("core", tracked: tracked) == ["NOTICE-001"])
            }

            @Test
            func `each notice read from a body holds the copyright line the check looks for`() {
                let bodies = Fleet.Repository.Policy.Body.all
                #expect(bodies.map(\.name) == ["Unicode", "IETF", "W3C", "WHATWG", "Ecma International", "NIST", "Adobe", "SIL Global"])
                #expect(bodies.map(\.notices.count) == [1, 1, 2, 1, 3, 1, 1, 1])
                #expect(bodies.allSatisfy { body in body.notices.allSatisfy { $0.text.contains(body.marker) } })
            }

            @Test(arguments: [
                "extension Font.Metrics {\n    public var bullet: Glyph { Glyph(scalar: \"\\u{2022}\", metrics: self) }\n}\n",
                "extension ISO.`32000`.`2`.Font {\n    static let regular = Font(resourceName: .f5, metrics: .courier) // 600\n}\n",
                "extension Font.Metrics {\n    public var hyphen: Glyph { Glyph(scalar: \"\\u{AD}\", metrics: self) }\n}\n",
                "extension Font.Metrics {\n    var other: Glyph { .`a 1` }\n}\n",
            ])
            func `a file named for a body's material that writes no value asks for no notice`(source: Swift.String) {
                #expect(Self.codes("core", source: source, tracked: ["Sources/Core/Font.Metrics.swift"]).isEmpty)
            }

            @Test(arguments: ["let widths = [32: 278]", "let names = [GlyphName(\"space\")]", "let ascender = 718", "let names = [\"\\nspace\"]", "let half = height / 2"])
            func `a file named for a body's material that writes a value asks for its notice`(source: Swift.String) {
                #expect(Self.codes("core", source: source, tracked: ["Sources/Core/Font.Metrics.swift"]) == ["NOTICE-001"])
            }

            @Test
            func `a source belongs to the innermost package that holds it, and one path twice is one file`() {
                let tracked: [Git.Path] = [
                    "a/Package.swift", "a/deep/Package.swift", "a/deep/Sources/Core/Font.Courier.swift", "a/deep/Sources/Core/Font.Courier.swift",
                ]
                let found = Fleet.Repository.Policy.Notices.findings(in: tracked, repository: .init(owner: "rule-codes", name: "core")) { _ in nil }
                #expect(found.count == 1)
                #expect(found.first?.message.hasPrefix("`a/deep/NOTICE.md` does not hold the notice of Adobe (`Adobe`), read at ") == true)
            }

            @Test
            func `a test that names a body's material asks for its notice, and a file outside sources and tests does not`() {
                let source = "// SOURCE: RFC 9110"
                #expect(Self.codes("core", source: source, tracked: ["Tests/Core Tests/A.swift"]) == ["NOTICE-001"])
                #expect(Self.codes("core", source: source, tracked: ["Benchmarks/A.swift"]).isEmpty)
            }

            @Test
            func `a package of the IETF without a number of an RFC asks for none`() {
                #expect(Self.codes("ietf-rfc-index").isEmpty)
                #expect(Self.codes("core", source: "// SOURCE: RFC index").isEmpty)
            }
        }
    }
#endif
