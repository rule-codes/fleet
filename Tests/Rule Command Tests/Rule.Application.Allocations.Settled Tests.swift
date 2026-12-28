#if Command
    import Rule
    import Testing

    @testable import Rule_Command

    @Suite struct `Rule.Application.Allocations.Settled Tests` {
        typealias Settled = Rule.Application.Allocations.Settled

        @Test
        func `only a count that ran to an end has results, and any other gives its first error`() {
            #expect(Settled.ran.isRun && Settled.stopped("x").isRun)
            #expect(!Settled.failed([]).isRun && !Settled.notbuilt([], []).isRun)
            #expect(Settled.ran.cause == nil)
            #expect(Settled.stopped("x").cause == "x")
            #expect(Settled.failed(["a", "b.swift:1:2: error: c"]).cause == "b.swift:1:2: error: c")
            #expect(Settled.notbuilt(["json"], ["a"]).cause == "a")
        }
    }
#endif
