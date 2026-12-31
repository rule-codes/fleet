#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Allocations.Settled Tests` {
        typealias Settled = Fleet.Application.Allocations.Settled

        @Test
        func `only a count that ran to an end has results, and any other gives its first error`() {
            #expect(Settled.ran.isRun && Settled.stopped("x").isRun)
            #expect(!Settled.failed([]).isRun && !Settled.notbuilt([], []).isRun)
            #expect(Settled.part(["Kit"]).isRun && Settled.part(["Kit"]).isWhole && Settled.part(["Kit"]).cause == nil)
            #expect(Settled.ran.isWhole && !Settled.stopped("x").isWhole && !Settled.failed([]).isWhole)
            #expect(Settled.ran.cause == nil)
            #expect(Settled.stopped("x").cause == "x")
            #expect(Settled.failed(["a", "b.swift:1:2: error: c"]).cause == "b.swift:1:2: error: c")
            #expect(Settled.notbuilt(["json"], ["a"]).cause == "a")
        }
    }
#endif
