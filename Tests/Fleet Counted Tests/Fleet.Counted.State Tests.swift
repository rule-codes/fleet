#if Command
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.State Tests` {
        @Test func `a reason the tool's call gave is the tool's failure, and every other one is the package's to count by hand`() {
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: "its call printed no count") == .tool)
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: "the compiler refused its call") == .tool)
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: "its call stopped the run") == .tool)
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: "its hand-written call printed no count") == .written)
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: "its hand-written file does not compile") == .written)
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: "no value for a parameter of type Kit.Handle") == .hand)
        }

        @Test func `a call over or a declaration not counted is red, and a count with neither is green, or empty without a call`() {
            #expect(Fleet.Counted.State(counted: 3, over: 0, uncounted: 2) == .red)
            #expect(Fleet.Counted.State(counted: 3, over: 1, uncounted: 0) == .red)
            #expect(Fleet.Counted.State(counted: 0, over: 0, uncounted: 1) == .red)
            #expect(Fleet.Counted.State(counted: 3, over: 0, uncounted: 0) == .green)
            #expect(Fleet.Counted.State(counted: 0, over: 0, uncounted: 0) == .empty)
        }

        @Test
        func `a state is told by its name`() {
            let states = [(2, 0, 0), (2, 1, 0), (2, 0, 1), (0, 0, 0)].map { Fleet.Counted.State(counted: $0.0, over: $0.1, uncounted: $0.2) }
            #expect(states.map { "\($0)" } == ["green", "red", "red", "empty"])
        }
    }
#endif
