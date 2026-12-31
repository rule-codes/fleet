#if Command
    import Fleet_Counted
    import Source
    import Source_Swift
    import Testing

    @Suite struct `Source.Swift.Vocabulary Tests` {
        @Test(
            arguments: [
                ("Kit::Byte", "Kit::Byte(bitPattern: 1)"), ("Cardinal", "1"), ("ASCII.Code", "65"), ("Tagged<Kit, Ordinal>", "1"), ("Tagged<Kit, Byte>", nil),
            ] as [(Swift.String, Swift.String?)]
        )
        func `the fleet's atoms are made from their literals`(type: Swift.String, expression: Swift.String?) {
            #expect(Source.Swift.Vocabulary.fleet.atom(type) == expression)
        }

        @Test func `each type with a known text is made from it`() {
            let names = Source.Swift.Vocabulary.fleet.texts.keys.sorted()
            #expect(
                names == [
                    "Email.Address", "Git.Object.ID", "Git.Ref.Name", "IETF.RFC.1123.Domain", "IETF.RFC.3339.FullDate", "IETF.RFC.6531.Mailbox",
                    "IETF.RFC.7515.Header",
                ]
            )
        }
    }
#endif
