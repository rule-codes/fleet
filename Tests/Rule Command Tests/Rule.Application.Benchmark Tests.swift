#if Command
    import Rule
    import Testing

    @testable import Rule_Command

    @Suite struct `Rule.Application.Benchmark Tests` {
        typealias Benchmark = Rule.Application.Benchmark

        static let steady = [100.0, 101, 102, 99, 100]

        static func round(_ before: [Swift.Double], _ after: [Swift.Double]) -> Benchmark.Result.Round {
            (before.map { ["pause": $0] }, after.map { ["pause": $0] })
        }

        static func verdicts(_ rounds: Benchmark.Result.Round...) -> [Benchmark.Verdict] {
            Benchmark.Result.judged(rounds).map(\.verdict)
        }

        @Test func `a benchmark is slower when its median is more than 5% higher and no run overlaps`() {
            #expect(Self.verdicts(Self.round(Self.steady, [110, 111, 109, 112, 110])) == [.slower])
            #expect(Self.verdicts(Self.round([110, 111, 109, 112, 110], Self.steady)) == [.faster])
        }

        @Test func `a benchmark whose median moves by 5% or less is the same`() {
            #expect(Self.verdicts(Self.round(Self.steady, Self.steady)) == [.same])
            #expect(Self.verdicts(Self.round(Self.steady, [105, 105, 105, 105, 105])) == [.same])
        }

        @Test func `a benchmark whose runs overlap is noisy`() {
            #expect(Self.verdicts(Self.round(Self.steady, [102, 130, 140, 135, 120])) == [.noisy])
        }

        @Test func `a benchmark that is slower in one set of runs and not in the next is noisy`() {
            let slow = Self.round(Self.steady, [110, 111, 109, 112, 110])
            #expect(Self.verdicts(slow, Self.round(Self.steady, Self.steady)) == [.noisy])
            #expect(Self.verdicts(slow, slow) == [.slower])
        }

        @Test func `a benchmark that one side lacks is named and not judged`() {
            let results = Benchmark.Result.judged([([["old": 1, "kept": 2]], [["new": 3, "kept": 2]])])
            #expect(results.map(\.name) == ["kept", "new", "old"])
            #expect(results.map(\.verdict) == [.same, .missing, .missing])
            #expect(results[1].line == "only on one side\tnew\tabsent\t3.0 ns (3.0...3.0)\t-")
        }

        @Test func `only a judged benchmark makes the state green`() {
            let judged = Benchmark.Result.judged([Self.round(Self.steady, Self.steady)])
            let slower = Benchmark.Result.judged([Self.round(Self.steady, [200])])
            let missing = Benchmark.Result.judged([([["old": 1]], [[:]])])
            #expect([[], missing, judged, slower].map { Benchmark.state(of: $0).name } == ["empty", "empty", "green", "red"])
            #expect([[], missing, judged, slower].map { Benchmark.state(of: $0).code } == [2, 2, 0, 1])
        }

        @Test func `the results are read from the lines the tests print`() {
            let output = """
                Test run started.
                benchmark timer armed: and cancelled: 512.5 ns per operation, median of 10 runs of 1000
                benchmark pause: 1.5e6 ns per operation, median of 10 runs of 20
                benchmark setup took a while
                """
            #expect(Benchmark.Runs.measured(in: output) == ["timer armed: and cancelled": 512.5, "pause": 1_500_000])
        }
    }
#endif
