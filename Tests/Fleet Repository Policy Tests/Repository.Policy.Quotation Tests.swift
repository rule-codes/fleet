#if Command
    import Git
    import Fleet
    import Fleet_Repository_Policy
    import Testing

    extension Fleet.Repository.Policy.Quotation {
        @Suite
        struct Test {
            static func codes(_ name: Swift.String, readme: Swift.String) -> [Swift.String] {
                Fleet.Repository.Policy.Index.findings(
                    in: ["README.md"],
                    repository: .init(owner: "rule-codes", name: name),
                    class: "product"
                ) { _ in
                    readme
                }
                .map(\.code)
            }

            static let long = "one two three four five six seven eight nine ten eleven"

            @Test(arguments: ["iso-3166-1", "iec-61966-2-1", "ieee-754", "itu-t-t-81", "smpte-st-12-1", "nen-7510", "fido-ctap"])
            func `a quotation of more than ten words from the body is a finding`(name: Swift.String) {
                #expect(Self.codes(name, readme: "The clause says \"\(Self.long)\" here.") == ["QUOTE-001"])
                #expect(Self.codes(name, readme: "> \(Self.long)") == ["QUOTE-001"])
            }

            @Test
            func `ten words, own words and other bodies hold`() {
                #expect(Self.codes("iso-3166-1", readme: "It says \"one two three four five six seven eight nine ten\".").isEmpty)
                #expect(Self.codes("iso-3166-1", readme: Self.long).isEmpty)
                #expect(Self.codes("w3c-svg", readme: "\"\(Self.long)\"").isEmpty)
            }

            @Test
            func `only the comments of a source are read`() {
                let comments = Fleet.Repository.Policy.Quotation.comments(of: "let a = \"\(Self.long)\"\n/// \"\(Self.long)\"")
                #expect(Fleet.Repository.Policy.Quotation.found(in: comments).count == 1)
            }

            @Test
            func `a quotation between curly marks or over lines that begin with a mark is read whole`() {
                #expect(Self.codes("iso-3166-1", readme: "It says “\(Self.long)” here.") == ["QUOTE-001"])
                #expect(Self.codes("iso-3166-1", readme: "It says “\(Self.long)").isEmpty)
                #expect(Self.codes("iso-3166-1", readme: "> one two three four five six\n> seven eight nine ten eleven") == ["QUOTE-001"])
                #expect(Self.codes("iso-3166-1", readme: "> one two three four five six\n> seven eight nine ten").isEmpty)
            }

            @Test(arguments: ["iso", "-", "isolation-kit"])
            func `a name that is a body's alone, or only begins like one, is no package of it`(name: Swift.String) {
                #expect(!Fleet.Repository.Policy.Quotation.covers(.init(owner: "rule-codes", name: .init(name))))
            }
        }
    }
#endif
