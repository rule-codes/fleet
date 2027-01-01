#if Command
    import Fleet
    import Fleet_Command
    import Fleet_Standard
    import Testing

    @Suite
    struct `Fleet.Application.Standard Tests` {
        static let verdict = Fleet.Standard.Verdict(
            clauses: 9,
            shown: 5,
            omitted: [.advice: 1, .later: 2],
            findings: [.unreached(.section("4"))]
        )

        @Test
        func `the last line has the totals`() {
            #expect(
                Fleet.Application.Standard.lines(Self.verdict, document: .rfc("1"), json: false) == [
                    "section 4: its tests run no public code of the package",
                    "red: RFC 1 has 9 clauses: 5 shown, 1 left out, 2 not done yet; 1 findings",
                ]
            )
            #expect(
                Fleet.Application.Standard.lines(Self.verdict, document: .rfc("1"), json: true) == [
                    #"{"finding":"section 4: its tests run no public code of the package"}"#,
                    #"{"document":"RFC 1","state":"red","clauses":9,"shown":5,"left out":1,"not done yet":2,"findings":1}"#,
                ]
            )
        }
    }
#endif
