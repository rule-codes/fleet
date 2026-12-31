#if Command
    import Fleet_Counted
    import Source
    import Source_Swift
    import Fleet
    import Testing

    @Suite
    struct `Source.Swift.Plan.Refusal.Cause Tests` {
        @Test
        func `a cause is told in the words of the report`() {
            let reasons = [Source::Source.Swift.Plan.Refusal.threw, Source::Source.Swift.Plan.Refusal.refused, Source::Source.Swift.Plan.Refusal.unbuilt]
            #expect(reasons.map { "\(Source::Source.Swift.Plan.Refusal.Cause(reason: $0))" } == ["count by hand", "tool failed", "written call failed"])
        }
    }
#endif
