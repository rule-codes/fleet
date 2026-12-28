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
    }
#endif
