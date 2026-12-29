#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Refusal.Cause Tests` {
        @Test
        func `a cause is told in the words of the report`() {
            let reasons = [Fleet.Counted.Refusal.threw, Fleet.Counted.Refusal.refused, Fleet.Counted.Refusal.unbuilt]
            #expect(reasons.map { "\(Fleet.Counted.Refusal.Cause(reason: $0))" } == ["count by hand", "tool failed", "written call failed"])
        }
    }
#endif
