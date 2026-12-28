#if Command
    import Fleet
    import Fleet_Limits
    import Testing

    @Suite struct `Fleet.Limits Tests` {
        @Test func `a runner without a test on this platform passes, and any other status is kept`() {
            #expect(Fleet.Limits.status(69) == 0)
            #expect(Fleet.Limits.status(0) == 0)
            #expect(Fleet.Limits.status(1) == 1)
            #expect(Fleet.Limits.status(152) == 152)
        }

        @Test func `a duration is spelled in whole milliseconds, the longest one too`() {
            #expect(Fleet.Limits.spelled(.milliseconds(200)) == "200 ms")
            #expect(Fleet.Limits.spelled(.microseconds(1_999_900)) == "1999 ms")
            #expect(Fleet.Limits.spelled(.microseconds(-1_999_900)) == "-1999 ms")
            #expect(Fleet.Limits.spelled(.seconds(Int64.max)) == "9223372036854775807000 ms")
        }

        @Test func `a target is live by the end of its name`() {
            #expect(Fleet.Limits.isLive(target: "PostgreSQL Live Tests"))
            #expect(!Fleet.Limits.isLive(target: "PostgreSQL Tests"))
        }
    }
#endif
