#if Command
    import Fleet
    import Fleet_Readme
    import Testing

    @Suite struct `Fleet.Readme.Metadata Tests` {
        typealias Metadata = Fleet.Readme.Metadata

        @Test(arguments: [
            ("k: |\n  a\n   b\n\n  c\n\nnext: x", "a\nb\n\nc"), ("k: >\n  a\n  b", "a b"), ("k: >", ""), ("k: 'it''s' more", "it's"), ("k: 'open", "open"),
            (#"k: "a\tb\nc\\d" more"#, "a\tb\nc\\d"), (#"k: "open\"#, "open\\"), ("k: a#b # c", "a#b"), ("k: #c", ""), ("k:   a  ", "a"), ("k: a\r", "a"),
            ("k : a", "a"), ("k: 1\nk: 2", "2"),
        ])
        func `a value is read in each form of YAML that metadata uses`(yaml: Swift.String, value: Swift.String) {
            #expect(Metadata(yaml: yaml).values["k"] == value)
        }

        @Test func `a comment, an item, an indented line and a line without a colon are no key`() {
            #expect(Metadata(yaml: "# a: 1\n- b: 2\n  c: 3\nd\n\ne: 5").values == ["e": "5"])
        }

        @Test func `an empty value is no description, class, vendor or clash`() {
            let metadata = Metadata(yaml: "description:\nclass:\nvendor:\nclash:\nvisibility: public")
            let row = metadata.row(repository: .init(owner: "o", name: "p"), manifest: .init())
            #expect(metadata.description == nil)
            #expect(metadata.kind == nil)
            #expect(row.vendor == nil)
            #expect(row.clash == nil)
            #expect(row.visibility == "public")
        }
    }
#endif
