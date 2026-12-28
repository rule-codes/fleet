#if Command
    import Git
    import Fleet
    import Fleet_Repository_Policy
    import Testing

    extension Fleet.Repository.Policy.Notices {
        @Suite
        struct Test {
            static let tracked: [Git.Path] = ["NOTICE.md", "Sources/Core/Core.swift"]

            static func codes(
                _ name: Swift.String,
                source: Swift.String = "enum Core {}",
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

            @Test(arguments: [
                "// SOURCE: the Unicode Character Database 17.0.0 (Scripts.txt)",
                "// SOURCE: RFC 9110, the table of section 18",
            ])
            func `a source that names a body's material asks for its notice`(source: Swift.String) {
                #expect(Self.codes("core", source: source) == ["NOTICE-001"])
            }

            @Test(arguments: ["// SOURCE: RFC 3986, Appendix A", "// SOURCE: ISO 4217", "let unicode = 1"])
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
                let read = Fleet.Repository.Policy.Body.all.filter { $0.notice != nil }
                #expect(read.map(\.name) == ["Unicode", "IETF", "WHATWG", "Ecma International", "NIST", "Adobe"])
                #expect(read.allSatisfy { $0.notice?.contains($0.marker) == true })
            }
        }
    }
#endif
