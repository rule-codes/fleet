#if Command
    import Source
    import Source_Swift
    import Git
    import Fleet
    import Fleet_Counted
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Allocations.Tally Tests` {
        typealias Tally = Fleet.Application.Allocations.Tally
        typealias Refusal = Source::Source.Swift.Plan.Refusal

        @Test
        func `each cause of a missing count is summed apart, and the tool's own by reason`() {
            var tally = Tally()
            tally.counted = 4
            tally.over = 1
            tally.absent = 2
            for reason in ["takes inout", Refusal.stopped, Refusal.refused, Refusal.stopped, Refusal.silent] { tally.take(uncounted: reason, recorded: false) }
            tally.take(uncounted: "takes inout", recorded: true)
            tally.unwritten = ["Kit.swift:1: error: x"]
            #expect([Refusal.Cause.hand, .tool, .written].map { tally.missing(by: $0).count } == [1, 3, 1] && tally.recorded == 1)
            #expect(tally.missing.count == 5)
            #expect(
                tally.summary(.ran, package: "kit", revision: nil)
                    == "red: 4 calls counted, 1 over, 5 public declarations not counted without a recorded reason: 1 to count by hand, 3 the tool failed on "
                    + "(\([(Refusal.stopped, 2), (Refusal.refused, 1)].sorted { $0.0 < $1.0 }.map { "\($0.0) \($0.1)" }.joined(separator: ", "))), "
                    + "1 with a hand-written call and no count (Kit.swift:1: error: x), 1 with a recorded reason"
            )
        }

        @Test
        func `a count that held, and one without a call, say so in one line`() {
            var tally = Tally()
            tally.absent = 2
            #expect(tally.summary(.ran, package: "kit", revision: nil) == "empty: no public call of kit was counted, 2 public declarations are not on this platform")
            tally.counted = 3
            tally.recorded = 1
            #expect(
                tally.summary(.ran, package: "kit", revision: nil)
                    == "green: 3 calls counted in a release build, every count held, 1 with a recorded reason, 2 public declarations are not on this platform"
            )
        }

        @Test
        func `a count that did not run says which package does not compile, or why it stopped`() {
            let tally = Tally()
            #expect(tally.summary(.failed(["x"]), package: "kit", revision: nil) == "notrun: the scratch package does not build or run; the compiler's messages are above")
            #expect(tally.summary(.stopped("it hung"), package: "kit", revision: nil) == "red: it hung")
            #expect(tally.summary(.notbuilt(["json", "path"], []), package: "kit", revision: nil) == "notbuilt: kit depends on json, path, which does not compile")
            #expect(
                tally.summary(.part(["Kit", "Low"]), package: "kit", revision: nil)
                    == "part: 0 calls counted, 0 over, 0 public declarations not counted without a recorded reason; 2 targets are left"
            )
        }

        @Test
        func `a fork's calls are summed by what the original gave for them`() {
            var tally = Tally()
            for original in [.counted(1), .counted(2), .counted(0), .lacks, .lacks, .uncounted("x"), nil] as [Fleet::Fleet.Counted.Original?] { tally.take(original) }
            #expect(
                tally.comparison(.init(commit: Git.Object.ID(rawValue: "b23bb44000000000000000000000000000000000")))
                    == "a fork: 3 calls compared with the original at b23bb4400000, 2 it lacks and 1 not counted in it held to zero rule"
            )
            #expect(tally.comparison(.init(commit: nil, unavailable: "no commit")).hasSuffix("the original, 2 it lacks and 1 not counted in it held to zero rule: no commit"))
        }
    }
#endif
