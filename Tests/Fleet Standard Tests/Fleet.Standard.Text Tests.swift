#if Command
    import Fleet
    import Fleet_Standard
    import Testing

    @Suite
    struct `Fleet.Standard.Text Tests` {
        static func ids(_ text: Swift.String) -> [Swift.String] {
            Fleet.Standard.Text(text).clauses.map(\.id.description)
        }

        @Test
        func `sections and grammar rules are read once each, without contents, margins and back matter`() {
            let text = """
                Table of Contents

                   1. Rows ..........................2
                   2. Codes .........................2

                Nobody                       Informational                      [Page 1]
                \u{0C}
                RFC 1                             Rows                      October 2005

                1.  Rows

                   A row is a line.

                   row   =  field *(COMMA field)
                   field = *%x20-7E
                   ROW   =  field
                   The value of x = y here.

                2.  Codes

                2.1.  100 Continue

                   It goes on.

                3.  References

                   [1]  Nobody.

                Appendix A.  Hints

                   None.

                A.1.  More

                   None.
                """
            #expect(Self.ids(text) == ["section 1", "section 2.1", "section A", "section A.1", "rule row", "rule field"])
        }

        @Test
        func `a section that only the contents name is counted`() {
            let text = """
                Table of Contents

                   1. Rows ..........................2
                      1.1. Short rows ...............2
                      1.2. References ...............2

                1.  Rows

                   A row is a line.

                   1.1.  Short rows
                """
            #expect(Self.ids(text) == ["section 1", "section 1.1"])
        }

        @Test
        func `a document without key words still has clauses, and one without numbers has none`() {
            #expect(Self.ids("1.  Rows\n\n   A row is a line.\n") == ["section 1"])
            #expect(Self.ids("Rows\n\n   A row MUST be a line.\n").isEmpty)
            #expect(Self.ids("28 Aug 1980\n\n   A row is a line.\n").isEmpty)
        }
    }

    extension `Fleet.Standard.Text Tests` {
        @Test
        func `a line that only looks like a rule is prose`() {
            #expect(Self.ids("1.  Rows\n\n   length = the number of octets in it.\n   row = 1*field\n") == ["section 1", "rule row"])
        }

        @Test
        func `a rule that begins with a count and no star is read`() {
            let text = """
                   date-fullyear   = 4DIGIT
                   date-month      = 2DIGIT  ; 01-12
                   time-second     = 2DIGIT  ; 00-58, 00-59, 00-60 based on leap second
                   partial-time    = time-hour ":" time-minute ":" time-second
                                     [time-secfrac]
                """
            #expect(Self.ids(text) == ["rule date-fullyear", "rule date-month", "rule time-second", "rule partial-time"])
        }

        @Test
        func `a statement of sample code is no rule`() {
            let text = """
                Appendix B. Day of the Week

                      /* split by century */
                      cent = year / 100;
                      year %= 100;
                """
            #expect(Self.ids(text) == ["section B"])
            #expect(Self.ids("1.  Digests\n\n   digest =      0x9294727a3638bb1c13f48ef8158bfc9d\n") == ["section 1"])
        }

        @Test
        func `a number more than two chapters ahead is no section`() {
            #expect(Self.ids("1.  Rows\n\n   A row.\n\n4.  Lost\n\n   A row.\n\n3.  Found\n\n   A row.\n") == ["section 1", "section 3"])
        }

        @Test
        func `a title is kept as it is written, and a section without text is none`() {
            let clauses = Fleet.Standard.Text("1.  Rows of text\n\n   A row.\n\n2.  Empty\n").clauses
            #expect(clauses == [.init(id: .section("1"), title: "Rows of text")])
        }
    }

    extension `Fleet.Standard.Text Tests` {
        @Test
        func `a list of sections counts only under the heading of a table of contents`() {
            #expect(Self.ids("   1. Rows ..........................2\n").isEmpty)
            #expect(Self.ids("Table of Contents\n\n   1. Rows ..........................2\n") == ["section 1"])
        }

        @Test
        func `the margins of a page fill no section`() {
            let text = """
                1.  Rows

                Nobody                       Informational                      [Page 1]
                RFC 1                             Rows                      October 2005

                2.  Codes

                   A code is a number.
                """
            #expect(Self.ids(text) == ["section 2"])
        }
    }

    extension `Fleet.Standard.Text Tests` {
        static let unnumbered = """
                                 User Datagram Protocol
                                 ----------------------

            Format
            ------

            A datagram has a header.

            Postel                                                          [page 1]
            \u{0C}
            User   Interface
            --------------

            It MUST allow the creation of ports.

            [page 2]                                                          Postel

            Empty
            -----

            References
            ----------

            [1]     Postel.
            """

        @Test
        func `a document without numbers has the sections whose titles are underlined, each named by its title`() {
            let text = Fleet.Standard.Text(Self.unnumbered)
            #expect(text.clauses == [.init(id: .section("format"), title: "Format"), .init(id: .section("user-interface"), title: "User Interface")])
            #expect(text.sentences.map(\.title) == ["It MUST allow the creation of ports."])
            #expect(text.sentences.first?.id.description.hasPrefix("sentence user-interface-") == true)
        }

        @Test
        func `an underlined title is no section where the sections have numbers`() {
            #expect(Self.ids("1.  Rows\n\n   A row.\n\nCodes\n-----\n\n   A code.\n") == ["section 1"])
        }
    }
#endif
