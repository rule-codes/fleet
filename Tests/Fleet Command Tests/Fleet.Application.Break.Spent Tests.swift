#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Break.Spent Tests` {
        typealias Spent = Fleet.Application.Break.Spent

        @Test
        func `the largest time a run can state is counted, and one past it is none`() {
            #expect(Spent(.milliseconds(Swift.UInt32.max))?.milliseconds == 4_294_967_295)
            #expect(Spent(.milliseconds(4_294_967_296)) == nil)
            #expect(Spent(.seconds(Swift.Int64.max)) == nil)
            #expect(Spent(.milliseconds(-1)) == nil)
            #expect(Spent(.zero) == .zero)
        }

        @Test
        func `a sum of the largest times is exact, and in seconds it is never less than what was spent`() {
            var sum = Spent(milliseconds: .max) + Spent(milliseconds: .max)
            #expect(sum.milliseconds == 8_589_934_590)
            #expect(sum.seconds == 8_589_935)
            sum += Spent(milliseconds: 10)
            #expect(sum.milliseconds == 8_589_934_600)
            #expect(Spent(milliseconds: 999).seconds == 1 && Spent(milliseconds: 1000).seconds == 2)
            #expect(Spent(milliseconds: 1500).spelled == "1500 ms")
        }

        @Test
        func `a time less a longer one is none`() {
            #expect(Spent(milliseconds: 9).less(Spent(milliseconds: 4)) == Spent(milliseconds: 5))
            #expect(Spent(milliseconds: 4).less(Spent(milliseconds: 4)) == .zero)
            #expect(Spent(milliseconds: 4).less(Spent(milliseconds: 9)) == .zero)
        }

        @Test
        func `the clock of a break follows from the time of the runs with nothing broken, unless that has no end`() throws {
            #expect(try Fleet.Application.Break.Trial.clock(after: .milliseconds(2500)) == 29)
            let largest = try Fleet.Application.Break.Trial.clock(after: .milliseconds(Swift.UInt32.max))
            #expect(largest == 12_884_924)
            #expect(Fleet.Application.Break.Trial.clock(beside: Swift.Int.max - 600) == Swift.Int.max)
            let error = #expect(throws: Fleet::Fleet.Error.self) { try Fleet.Application.Break.Trial.clock(after: .seconds(Swift.Int64.max)) }
            #expect(error.map { "\($0)" }?.contains("too long to try a break") == true)
        }
    }
#endif
