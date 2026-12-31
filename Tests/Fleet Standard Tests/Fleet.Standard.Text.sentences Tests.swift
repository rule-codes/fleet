#if Command
    import Fleet
    import Fleet_Standard
    import Testing

    @Suite
    struct `Fleet.Standard.Text.sentences Tests` {
        static let text = """
            1.  Rows

               The key words "MUST", "MUST NOT", "REQUIRED", and "SHOULD" are
               read as they are.  A row MUST be a line, e.g. A short one.  It
               may be empty.

               A reader SHOULD NOT guess.  A writer is REQUIRED to end each non-
               empty row, and it

            Nobody                       Informational                      [Page 1]
            \u{0C}
            RFC 1                             Rows                      October 2005


               MUST say so.

            2.  Transform References

               Each MUST be kept.

            3.  Normative References

               [1]  A reader MUST read it.
            """

        @Test
        func `each sentence that binds is read once, over page breaks, with its section`() {
            let sentences = Fleet.Standard.Text(Self.text).sentences
            #expect(
                sentences.map(\.title) == [
                    "A row MUST be a line, e.g. A short one.",
                    "A reader SHOULD NOT guess.",
                    "A writer is REQUIRED to end each non-empty row, and it MUST say so.",
                    "Each MUST be kept.",
                ]
            )
            #expect(sentences.first?.id.description.hasPrefix("sentence 1-") == true)
            #expect(Fleet.Standard.Text(Self.text).clauses.map(\.id.description) == ["section 1", "section 2"])
        }

        @Test
        func `a sentence keeps its name when another sentence goes`() {
            let whole = Fleet.Standard.Text(Self.text).sentences.map(\.id)
            let cut = Fleet.Standard.Text(Self.text.replacing("A row MUST be a line, e.g. A short one.", with: "")).sentences.map(\.id)
            #expect(cut == Swift.Array(whole.dropFirst()))
        }

        @Test
        func `a page that ends right below a heading tears nothing, and a paragraph over a page break is one`() {
            let page = "RFC 1                             Rows                      October 2005"
            func titles(_ text: Swift.String) -> [Swift.String] { Fleet.Standard.Text(text).sentences.map(\.title) }
            #expect(titles("1.  Rows\n\(page)\n\n   A row MUST end.\n") == ["A row MUST end."])
            #expect(titles("1.  Rows\n\n   A row\n\n\(page)\n\n   MUST end.\n\n   It MUST NOT grow\n") == ["A row MUST end.", "It MUST NOT grow"])
            #expect(titles("1.  Rows\n\n   A row ends.\n\n\(page)\n\n   it MUST end\n") == ["it MUST end"])
        }

        @Test
        func `the sentences are clauses only once one of them is named`() throws(Fleet.Error) {
            let plain = Fleet.Standard(document: "RFC 1")
            #expect(plain.clauses(in: Self.text).map(\.id.description) == ["section 1", "section 2"])
            let id = Fleet.Standard.Text(Self.text).sentences.first?.id.description ?? ""
            let asking = try Fleet.Standard(
                parsing: #"{"document": "RFC 1", "left out": [{"clauses": ["\#(id)"], "reason": "advice", "why": "a"}]}"#
            )
            #expect(asking.clauses(in: Self.text).count == 6)
        }

        @Test
        func `a count before a group or a prose value makes a rule`() {
            let ids = Fleet.Standard.Text("1.  Rows\n\n   IPv6address =    6( h16 \":\" ) ls32\n   path-empty    = 0<pchar>\n").clauses.map(\.id.description)
            #expect(ids == ["section 1", "rule IPv6address", "rule path-empty"])
        }
    }
#endif
