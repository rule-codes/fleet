#if Command
    import JSON
    import Testing

    @testable import Fleet_Command

    @Suite struct `JSON.rows Tests` {
        @Test
        func `the rows of a document are the document itself, or the array under a name`() throws {
            #expect(try JSON.parse("[1, 2]").rows(named: "rows")?.count == 2)
            #expect(try JSON.parse(#"{"rows": [1]}"#).rows(named: "rows")?.count == 1)
            #expect(try JSON.parse(#"{"rows": 1}"#).rows(named: "rows") == nil)
        }
    }
#endif
