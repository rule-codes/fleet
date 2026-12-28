#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Callgrind Tests` {
        @Test
        func `each dump gives the instructions of the call and size it is named for`() {
            let output = """
                # callgrind format
                part: 1
                desc: Trigger: Client Request: Kit.sum(_:) grows with its input\t1024
                summary: 6301731
                totals: 6301731
                part: 2
                desc: Trigger: Client Request: Kit.sum(_:) grows with its input\t2048
                summary: 25186339
                totals: 25186339
                part: 3
                desc: Trigger: Program termination
                summary: 7
                totals: 7
                """
            #expect(Fleet.Counted.Callgrind.instructions(output) == ["Kit.sum(_:) grows with its input": [1024: 6_301_731, 2048: 25_186_339]])
        }

        @Test
        func `a run that counted nothing gives none`() {
            #expect(Fleet.Counted.Callgrind.instructions("").isEmpty)
        }
    }
#endif
