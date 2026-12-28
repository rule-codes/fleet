#if Command
    import Rule
    import Testing

    @testable import Rule_Command

    @Suite struct `Rule.Application.Allocations.Place Tests` {
        typealias Place = Rule.Application.Allocations.Place

        @Test
        func `places stand by file, and in a file by line`() {
            let places = [Place(file: "b", line: 1), Place(file: "a", line: 10), Place(file: "a", line: 9)]
            #expect(places.sorted() == [Place(file: "a", line: 9), Place(file: "a", line: 10), Place(file: "b", line: 1)])
            #expect(!(places[0] < places[0]))
        }
    }
#endif
