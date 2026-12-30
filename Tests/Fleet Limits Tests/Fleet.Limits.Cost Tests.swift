#if Command
    import Fleet
    import Fleet_Limits
    import Testing

    @Suite struct `Fleet.Limits.Cost Tests` {
        @Test func `the last line's user and system time are added`() {
            #expect(Fleet.Limits.Cost.processor("0.021 0.017\n") == .milliseconds(38))
            #expect(Fleet.Limits.Cost.processor("bash: line 3: 7 CPU time limit exceeded\n2.002 0.001\n") == .milliseconds(2003))
            #expect(Fleet.Limits.Cost.processor("57.353123 11.999600\n") == .milliseconds(69_353))
            #expect(Fleet.Limits.Cost.processor("") == nil)
        }

        @Test(arguments: ["inf 1", "nan 0", "1e300 0", "-inf inf"]) func `a time no duration holds is no time`(times: String) {
            #expect(Fleet.Limits.Cost.processor(times) == nil)
        }
    }
#endif
