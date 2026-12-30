#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Facts Tests` {
        typealias Facts = Fleet.Trap.Facts

        @Test func `a value shown to be another than a number is so until it is written or its name is given again`() {
            var facts = Facts()
            facts.aliases["n"] = "a.count"
            facts.set("n", isNot: 0)
            #expect(facts.isNot("n", 0) && facts.isNot("a.count", 0))
            #expect(!facts.isNot("n", 1) && !facts.isNot("a", 0))
            var written = facts
            written.forget(["a"])
            #expect(!written.isNot("a.count", 0))
            var named = facts
            named.shadow(["a"])
            #expect(!named.isNot("a.count", 0))
            facts.forget(["b"])
            facts.shadow(["b"])
            #expect(facts.isNot("a.count", 0))
            facts.set("c-b", isNot: 0)
            #expect(!facts.isNot("c-b", 0))
        }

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
