#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Allocations.Halted Tests` {
        @Test
        func `the pattern that skips a call takes its name literally`() {
            let halted = Fleet.Application.Allocations.Halted(test: "t", name: "a.b(c:) + [d]", why: "timed out")
            #expect(halted.pattern == #"/`?a\.b\(c:\) \+ \[d\]`?\("#)
            #expect(halted.text == "the hand-written counted call \"t\" timed out")
        }

        @Test
        func `names share a pattern until its length is reached, and a longer name has one alone`() {
            typealias Halted = Fleet.Application.Allocations.Halted
            #expect(Halted.patterns(of: ["ab", "cd", "ef"], limit: 6) == [#"/`?(ab|cd)`?\("#, #"/`?(ef)`?\("#])
            #expect(Halted.patterns(of: ["abcdef", "g", "h"], limit: 4) == [#"/`?(abcdef)`?\("#, #"/`?(g|h)`?\("#])
            #expect(Halted.patterns(of: ["a.b"]) == [#"/`?(a\.b)`?\("#])
            #expect(Halted.patterns(of: []) == [])
        }
    }
#endif
