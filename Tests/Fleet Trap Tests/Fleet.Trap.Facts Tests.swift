#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Facts Tests` {
        typealias Facts = Fleet.Trap.Facts

        @Test func `a value is below itself only where a chain of bounds comes back to it`() {
            var facts = Facts()
            #expect(!facts.isBelow("a", "a"))
            #expect(facts.isAtMost("a", "a"))
            facts.set("a", atMost: "b")
            facts.set("b", atMost: "a")
            #expect(!facts.isBelow("a", "a"))
            facts.set("b", below: "a")
            #expect(facts.isBelow("a", "a"))
        }

        @Test func `two values are apart where either is below the other`() {
            var facts = Facts()
            facts.set("a", below: "b")
            #expect(facts.proves(.apart("a", "b")))
            #expect(facts.proves(.apart("b", "a")))
            #expect(!facts.proves(.apart("a", "c")))
            facts.take(.apart("c", "a"))
            #expect(!facts.proves(.apart("a", "c")))
        }
    }
#endif
