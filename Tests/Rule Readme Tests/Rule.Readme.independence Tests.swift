#if Command
    import Rule
    import Rule_Readme
    import Testing

    @Suite
    struct `Rule.Readme.independence Tests` {
        static func line(_ name: Swift.String, of owner: Swift.String = "rule-codes", kind: Swift.String? = "standard", product: Swift.String) -> Swift.String? {
            let repository = Rule.Repository.Slug(owner: owner, name: name)
            return Rule.Readme.independence(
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
        func `a package that is no standard, and one whose publisher is neither a body nor a company, have no line`() {
            #expect(Self.line("buffer", kind: "atom", product: "Buffer") == nil)
            #expect(Self.line("commonmark", product: "CommonMark") == nil)
            #expect(Self.line("ietf-rfc-3339", kind: "composition", product: "IETF RFC 3339") == nil)
        }
    }
#endif
