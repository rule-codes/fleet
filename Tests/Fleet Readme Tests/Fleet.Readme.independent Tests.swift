#if Command
    import Fleet
    import Fleet_Laws
    import Fleet_Readme
    import Fleet_Test_Support
    import Testing

    @Suite(.instance)
    struct `Fleet.Readme.independent Tests` {
        static func line(_ name: Swift.String, of owner: Swift.String = "rule-codes", kind: Swift.String? = "standard", product: Swift.String) -> Swift.String? {
            let repository = Fleet.Repository.Slug(owner: owner, name: name)
            return Fleet.Readme.independence(
                of: repository,
                row: .init(repository: repository, kind: kind, description: "Use this package."),
                manifest: .init(products: [.init(name: product, kind: "library")])
            )
        }

        @Test
        func `a standard names its designation and its body`() {
            #expect(
                Self.line("ietf-rfc-3339", product: "IETF RFC 3339")
                    == "An independent implementation of IETF RFC 3339. Not affiliated with, endorsed by or certified by the IETF."
            )
        }

        @Test
        func `a company's document and a company's API name the company`() {
            #expect(Self.line("microsoft-pe", product: "Microsoft PE") == "Not affiliated with or endorsed by Microsoft.")
            #expect(
                Self.line("openai-api", of: "rule-interfaces", kind: nil, product: "OpenAI API")
                    == "An unofficial interface for the OpenAI API. Not affiliated with or endorsed by OpenAI."
            )
        }

        @Test
        func `a Unicode document says what the Unicode Consortium asks`() {
            #expect(
                Self.line("unicode-uax-29", product: "Unicode UAX 29")
                    == "An independent implementation of Unicode UAX 29, not in any way associated with or endorsed or sponsored by Unicode, Inc. (aka The Unicode Consortium)."
            )
        }

        @Test
        func `a namespace names its body and claims no document`() {
            #expect(Self.line("ietf-rfc", product: "IETF RFC") == "Not affiliated with, endorsed by or certified by the IETF.")
            #expect(Self.line("nist-publications", product: "NIST") == "Not affiliated with, endorsed by or certified by NIST.")
            #expect(
                Self.line("unicode-publications", product: "Unicode")
                    == "This package is not in any way associated with or endorsed or sponsored by Unicode, Inc. (aka The Unicode Consortium)."
            )
        }

        @Test
        func `a document named without its publisher names its body`() {
            #expect(
                Self.line("openapi", product: "OpenAPI")
                    == "An independent implementation of OpenAPI. Not affiliated with, endorsed by or certified by the OpenAPI Initiative."
            )
        }

        @Test
        func `the check asks for the line, and writing replaces an older one without calling it a person's text`() throws {
            let repository = Fleet.Repository.Slug(owner: "rule-codes", name: "ietf-rfc-3339")
            let readme = Fleet.Readme.render(
                repository: repository,
                row: .init(repository: repository, kind: "standard", description: "Use this package."),
                manifest: .init(products: [.init(name: "IETF RFC 3339", kind: "library")]),
                interface: nil,
                laws: .init()
            )
            let line = try #require(Self.line("ietf-rfc-3339", product: "IETF RFC 3339"))
            #expect(readme.split(separator: "\n", omittingEmptySubsequences: false)[2] == line[...])
            let without = readme.replacing("\(line)\n\n", with: "")
            #expect(Fleet.Readme.findings(existing: readme, generated: readme).isEmpty)
            #expect(Fleet.Readme.findings(existing: without, generated: readme).map(\.code) == ["README-GENERATED", "README-INDEPENDENCE"])
            for name in ["ietf-rfc-3339", "ietf-rfc", "microsoft-pe", "unicode-uax-29", "unicode-publications"] {
                let written = try #require(Self.line(name, product: "Product"))
                #expect(Fleet.Readme.handwritten(in: readme.replacing(line, with: written)).isEmpty)
            }
        }

        @Test
        func `a person's sentence that starts like the line stays a person's text`() {
            let own = "An independent implementation of RFC 3339 that also reads leap seconds."
            let readme = "# ietf-rfc-3339\n\nUse this package.\n\n\(own)\n\nClass: standard.\n"
            #expect(Fleet.Readme.handwritten(in: readme) == [own])
        }

        @Test
        func `a package that is no standard, and one whose publisher is neither a body nor a company, have no line`() {
            #expect(Self.line("buffer", kind: "atom", product: "Buffer") == nil)
            #expect(Self.line("commonmark", product: "CommonMark") == nil)
            #expect(Self.line("ietf-rfc-3339", kind: "composition", product: "IETF RFC 3339") == nil)
        }
    }
#endif
