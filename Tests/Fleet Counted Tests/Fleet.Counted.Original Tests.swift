#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Original Tests` {
        @Test
        func `a call may make as many allocations as in the original, or as expected without one`() {
            typealias Original = Fleet.Counted.Original
            #expect(Original.holds(count: 2, expected: 0, original: .counted(2)))
            #expect(!Original.holds(count: 3, expected: 5, original: .counted(2)))
            #expect(Original.holds(count: 0, expected: 0, original: .lacks))
            #expect(!Original.holds(count: 1, expected: 0, original: .lacks))
            #expect(Original.holds(count: 1, expected: 1, original: nil))
            #expect(!Original.holds(count: 2, expected: 1, original: nil))
        }

        @Test
        func `a call with a stated count holds at it and is over above it, whatever the original made`() {
            typealias Original = Fleet.Counted.Original
            #expect(Original.holds(count: 3, expected: 0, original: .counted(2), stated: 3))
            #expect(!Original.holds(count: 4, expected: 9, original: .counted(2), stated: 3))
        }

        @Test
        func `each answer of the original is told in words`() {
            let answers: [Fleet.Counted.Original] = [.counted(2), .lacks, .lacksOverload("Kit.run(_:Int)"), .uncounted("it traps")]
            #expect(
                answers.map(\.text) == [
                    "original 2", "the original has no such call", "the original has no such overload: Kit.run(_:Int)",
                    "not counted in the original: it traps",
                ]
            )
        }
    }
#endif
