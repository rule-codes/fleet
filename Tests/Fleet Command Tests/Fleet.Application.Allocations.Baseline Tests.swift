#if Command
    import Source
    import Source_Swift
    import Cardinal
    import Git
    import JSON
    import Fleet
    import Fleet_Counted
    import Sweep
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Allocations.Baseline Tests` {
        static let original = Fleet.Counted.Baseline(
            commit: Git.Object.ID(rawValue: "b23bb44000000000000000000000000000000000"),
            counts: [
                .init(target: "Kit", call: "equal()"): .init(count: 6, values: ""),
                .init(target: "Kit", call: "more()"): .init(count: 6, values: ""),
                .init(target: "Kit", call: "fewer()"): .init(count: 6, values: ""),
            ],
            reasons: [.init(target: "Kit", call: "refused()"): "the compiler refused it"]
        )

        static func found(_ call: Swift.String, in baseline: Fleet.Counted.Baseline?) -> Fleet.Counted.Original? {
            baseline?.original(of: .init(target: "Kit", call: call), alone: [call], on: "")
        }

        static func judged(_ call: Swift.String, _ count: Swift.Int, in baseline: Fleet.Counted.Baseline?) -> Swift.Bool {
            Fleet.Counted.Original.holds(count: count, expected: 0, original: Self.found(call, in: baseline))
        }

        @Test
        func `a fork's call holds at the original's count or below it, and is over by one more`() {
            #expect(Self.judged("equal()", 6, in: Self.original))
            #expect(!Self.judged("more()", 7, in: Self.original))
            #expect(Self.judged("fewer()", 5, in: Self.original))
        }

        @Test
        func `a call the original lacks or did not count is held to zero and named`() {
            #expect(Self.found("new()", in: Self.original) == .lacks)
            #expect(!Self.judged("new()", 1, in: Self.original))
            #expect(Self.judged("new()", 0, in: Self.original))
            #expect(Self.found("refused()", in: Self.original) == .uncounted("the compiler refused it"))
            #expect(!Self.judged("refused()", 1, in: Self.original))
            let gone = Fleet.Counted.Baseline(commit: nil, unavailable: "it does not build")
            #expect(Self.found("equal()", in: gone) == .uncounted("it does not build"))
            #expect(!Self.judged("equal()", 6, in: gone))
        }

        @Test
        func `an owner spelled with its module on either side is the same call`() {
            let call = { Fleet.Counted.Baseline.Call(target: "Kit", call: $0) }
            let count = { Fleet.Counted.Baseline.Count(count: $0, values: "") }
            let baseline = Fleet.Counted.Baseline(
                commit: nil,
                counts: [
                    call("Collection.chunked(by:)"): count(2), call("Swift::Sequence.uniqued(on:)"): count(3), call("Bag.all"): count(4),
                    call("Swift::Bag.all"): count(5),
                ],
                reasons: [call("Swift::Set.refused()"): "the compiler refused it"]
            )
            #expect(Self.found("Swift::Collection.chunked(by:)", in: baseline) == .counted(2))
            #expect(Self.found("Sequence.uniqued(on:)", in: baseline) == .counted(3))
            #expect(Self.found("Foundation::Sequence.uniqued(on:)", in: baseline) == .counted(3))
            #expect(Self.found("Set.refused()", in: baseline) == .uncounted("the compiler refused it"))
            #expect(Self.found("Bag.all", in: baseline) == .counted(4))
            #expect(Self.found("Swift::Bag.all", in: baseline) == .counted(5))
            #expect(baseline.original(of: .init(target: "Other", call: "Collection.chunked(by:)"), alone: ["Collection.chunked(by:)"], on: "") == .lacks)
        }

        @Test
        func `an overload is held to the same overload, and one the original lacks is named`() {
            let call = { (type: Swift.String) in Fleet.Counted.Baseline.Call(target: "Kit", call: "Big.*(_: Big, _: \(type))", labels: "Big.*(_:_:)") }
            let baseline = Fleet.Counted.Baseline(
                commit: nil,
                counts: [call("Big"): .init(count: 4, values: ""), call("Double"): .init(count: 19, values: "")]
            )
            #expect(baseline.original(of: call("Big"), alone: [], on: "") == .counted(4))
            #expect(baseline.original(of: call("Double"), alone: [], on: "") == .counted(19))
            #expect(baseline.original(of: call("Int"), alone: [], on: "") == .lacksOverload("Big.*(_: Big, _: Int)"))
        }

        @Test
        func `a call whose parameter type changed is the original's only call of that name`() {
            let baseline = Fleet.Counted.Baseline(
                commit: nil,
                counts: [.init(target: "Kit", call: "Kit.read(_: [Word])", labels: "Kit.read(_:)"): .init(count: 2, values: "")]
            )
            let call = Fleet.Counted.Baseline.Call(target: "Kit", call: "Kit.read(_: [UInt])", labels: "Kit.read(_:)")
            #expect(baseline.original(of: call, alone: [call.labels], on: "") == .counted(2))
            #expect(baseline.original(of: call, alone: [], on: "") == .lacksOverload("Kit.read(_: [UInt])"))
        }

        @Test
        func `a where clause parts two overloads, and is no other call where only one has the signature`() {
            let call = { (type: Swift.String, clause: Swift.String) in
                Fleet.Counted.Baseline.Call(target: "Kit", call: "Subject.send(_:\(type))\(clause)", labels: "Subject.send(_:)")
            }
            let baseline = Fleet.Counted.Baseline(
                commit: nil,
                counts: [call("Element", " where Element:Sendable"): .init(count: 2, values: ""), call("Ending", ""): .init(count: 5, values: "")]
            )
            let element = call("Element", "")
            #expect(baseline.original(of: element, alone: [element.signature], on: "") == .counted(2))
            #expect(baseline.original(of: element, alone: [], on: "") == .lacksOverload("Subject.send(_:Element)"))
            #expect(baseline.original(of: call("Element", " where Element:Sendable"), alone: [], on: "") == .counted(2))
        }

        @Test
        func `a count on other values is no comparison`() {
            let baseline = Fleet.Counted.Baseline(commit: nil, counts: [.init(target: "Kit", call: "Big.text"): .init(count: 1, values: "Big()")])
            let call = Fleet.Counted.Baseline.Call(target: "Kit", call: "Big.text")
            #expect(baseline.original(of: call, alone: [call.labels], on: "Big()") == .counted(1))
            #expect(baseline.original(of: call, alone: [call.labels], on: "Big(1)") == .uncounted(Fleet.Counted.Baseline.elsewhere))
        }

        @Test
        func `a package that is no fork is held to zero`() {
            #expect(!Self.judged("equal()", 6, in: nil))
            #expect(Self.judged("equal()", 0, in: nil))
        }

        @Test
        func `a line shows both numbers`() {
            let line = Fleet.Application.Allocations.line(
                target: "Kit",
                call: "equal()",
                count: 6,
                expected: 0,
                byHand: false,
                original: .counted(6)
            )
            #expect(line.contains("\"original\":6"))
            #expect(line.contains("\"expected\":6"))
            #expect(line.contains("\"held\""))
        }

        @Test
        func `the sweep reads a line that names the original`() throws {
            let line = Fleet.Application.Allocations.line(target: "Kit", call: "more()", count: 7, expected: 0, byHand: false, original: .counted(6))
            guard case .count(let read) = try Sweep.Allocations.Line(json: try JSON.parse(line)) else {
                Issue.record("not a count: \(line)")
                return
            }
            #expect(read.verdict == "over")
            #expect("\(read.expected)" == "6")
        }

        @Test
        func `the original's counts are kept and read back`() {
            let read = Fleet.Counted.Baseline(kept: Self.original.kept, commit: Self.original.commit)
            #expect(read == Self.original)
        }
    }
#endif
