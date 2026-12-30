#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Swift.Duration Tests` {
        @Test
        func `a duration has its whole milliseconds, a very long one too`() {
            #expect(Swift.Duration.zero.milliseconds == 0)
            #expect(Swift.Duration.microseconds(1_999).milliseconds == 1)
            #expect((Swift.Duration.seconds(3) + .milliseconds(4)).milliseconds == 3_004)
            #expect(Swift.Duration.seconds(Swift.Int64.max).milliseconds == 9_223_372_036_854_775_807_000)
        }

        @Test
        func `a duration has its whole seconds, and one too long for a number the largest`() {
            #expect(Swift.Duration.zero.whole == 0)
            #expect(Swift.Duration.milliseconds(1_999).whole == 1)
            #expect(Swift.Duration.milliseconds(-1_999).whole == -1)
            #expect(Swift.Duration.seconds(Swift.Int64.max).whole == .max)
            #expect((Swift.Duration.seconds(Swift.Int64.max) * 2).whole == .max)
        }
    }
#endif
