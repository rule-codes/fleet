#if Command
    import JSON
    import Fleet
    import Sweep
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Steadiness Tests` {
        static func result(_ state: Sweep.State, content: Swift.String = "c", compiler: Swift.String = "6.4", _ attempts: [Sweep.Attempt]) -> Sweep.Result {
            .init(
                name: "alpha",
                owner: "stack",
                state: state,
                detail: "",
                part: "linux-1",
                tests: 4,
                passed: 4,
                measurement: .init(content: content, beneath: [:], outside: [:], compiler: compiler, machine: "m", check: "k"),
                attempts: attempts
            )
        }

        static let failed = Sweep.Attempt(kind: .failed, detail: "a", tests: ["A/a()"])
        static let passed = Sweep.Attempt(kind: .passed, detail: "")
        static let network = Sweep.Attempt(kind: .network, detail: "")

        @Test func `a test that failed in one sweep and passes in the next on the same content is unstable, and no further run clears it`() throws {
            var steadiness = Fleet.Sweep.Steadiness()
            let settled1 = steadiness.settle(Self.result(.red, [Self.failed]))
            #expect(settled1.unstable == nil)
            for _ in 0..<3 {
                let later = steadiness.settle(Self.result(.green, [Self.passed]))
                #expect(later.state == .red)
                #expect(later.unstable == ["A/a()"])
                #expect(later.detail.contains("A/a()"))
                steadiness = .init(lines: steadiness.lines)
            }
            let settled2 = steadiness.settle(Self.result(.green, compiler: "6.5", [Self.passed]))
            #expect(settled2.unstable == ["A/a()"])
        }

        @Test func `a test that passed before and fails now on the same content is unstable`() {
            var steadiness = Fleet.Sweep.Steadiness()
            let settled3 = steadiness.settle(Self.result(.green, [Self.passed]))
            #expect(settled3.state == .green)
            let settled4 = steadiness.settle(Self.result(.red, [Self.failed]))
            #expect(settled4.unstable == ["A/a()"])
        }

        @Test func `new content clears the mark, and a failure under another compiler makes none`() {
            var steadiness = Fleet.Sweep.Steadiness()
            var marked = Self.result(.red, [Self.failed, Self.passed])
            marked.unstable = ["A/a()"]
            let settled5 = steadiness.settle(marked)
            #expect(settled5.unstable == ["A/a()"])
            let settled6 = steadiness.settle(Self.result(.green, content: "d", [Self.passed]))
            #expect(settled6.state == .green)
            let settled7 = steadiness.settle(Self.result(.red, content: "e", [Self.failed]))
            #expect(settled7.unstable == nil)
            let settled8 = steadiness.settle(Self.result(.green, content: "e", compiler: "6.5", [Self.passed]))
            #expect(settled8.state == .green)
        }

        @Test func `three attempts in a row that the machine or the network failed raise an alarm, over several sweeps too`() {
            var steadiness = Fleet.Sweep.Steadiness()
            _ = steadiness.settle(Self.result(.notrun, [Self.network, Self.network]))
            #expect(steadiness.outage(among: []) == nil)
            _ = steadiness.settle(Self.result(.notrun, []))
            _ = steadiness.settle(Self.result(.notrun, [Self.network]))
            #expect(steadiness.outage(among: ["stack/alpha"])?.contains("stack/alpha") == true)
            #expect(steadiness.outage(among: ["stack/beta"]) == nil)
            _ = steadiness.settle(Self.result(.green, [Self.network, Self.passed]))
            #expect(steadiness.outage(among: []) == nil)
        }

        @Test func `a repository the runner may no longer read ends the count of outages`() {
            var steadiness = Fleet.Sweep.Steadiness()
            _ = steadiness.settle(Self.result(.notrun, [Self.network, Self.network, Self.network]))
            #expect(steadiness.outage(among: []) != nil)
            _ = steadiness.settle(Self.result(.notrun, [.init(kind: .failed, detail: "its checkout is \(Fleet.Sweep.Outage.unreadable)")]))
            #expect(steadiness.outage(among: []) == nil)
        }

        @Test func `a repository that is for another platform ends the count of outages, also after a build that was killed`() {
            for attempts in [[], [Self.network]] {
                var steadiness = Fleet.Sweep.Steadiness()
                _ = steadiness.settle(Self.result(.notrun, [Self.network, Self.network, Self.network]))
                #expect(steadiness.outage(among: []) != nil)
                _ = steadiness.settle(Self.result(.offplatform, attempts))
                #expect(steadiness.outage(among: []) == nil)
            }
        }

        @Test func `two lines of one repository, kept from two sweeps at once, are read as one`() {
            var one = Fleet.Sweep.Steadiness()
            _ = one.settle(Self.result(.red, [Self.failed]))
            var other = Fleet.Sweep.Steadiness()
            _ = other.settle(Self.result(.green, [Self.passed]))
            var both = Fleet.Sweep.Steadiness(lines: one.lines + other.lines)
            #expect(both.lines.count == 1)
            let settled9 = both.settle(Self.result(.green, [Self.passed]))
            #expect(settled9.unstable == ["A/a()"])
        }

        @Test func `a first failure is one before the last attempt that the package caused`() {
            #expect(Self.result(.green, [Self.failed, Self.passed]).failedFirst)
            #expect(!Self.result(.green, [Self.network, Self.passed]).failedFirst)
            #expect(!Self.result(.red, [Self.failed]).failedFirst)
        }

        @Test func `an unstable result is never reused, and a reused one adds no attempt`() {
            var unstable = Self.result(.red, [Self.failed, Self.passed])
            unstable.unstable = ["A/a()"]
            #expect(!Fleet.Sweep.Stored.decides(unstable))
            #expect(Fleet.Sweep.Stored.decides(Self.result(.red, [Self.failed])))
            var reused = Self.result(.green, [Self.failed, Self.passed])
            reused.origin = .init(run: "run/1", at: "2026-12-24T10:00:00Z")
            #expect(!reused.failedFirst)
        }
    }

    extension `Fleet.Sweep.Steadiness Tests` {
        typealias Steadiness = Fleet.Sweep.Steadiness

        @Test func `a stored line is read with what it states, and one without a name is none`() throws {
            let lines = try [#"{"name":"stack/b"}"#, #"{"key":"k"}"#, #"{"name":"stack/a","key":"k","inputs":["i"],"passed":true,"failed":["f"],"unstable":["u"],"outages":2}"#].map {
                try JSON.parse($0)
            }
            #expect(
                Steadiness(lines: lines).lines.map { $0.serialize() } == [
                    #"{"name":"stack/a","key":"k","inputs":["i"],"passed":true,"failed":["f"],"unstable":["u"],"outages":2}"#,
                    #"{"name":"stack/b","key":"","inputs":[],"passed":false,"failed":[],"unstable":[],"outages":0}"#,
                ]
            )
        }

        @Test func `two lines of one repository share what was unstable, and what passed only under one key`() throws {
            func entry(_ key: Swift.String, second: Swift.String) throws -> Swift.String {
                let lines = try [#"{"name":"a","key":"\#(key)","passed":true,"unstable":["u"]}"#, #"{"name":"a","key":"k","failed":["f"]\#(second)}"#].map { try JSON.parse($0) }
                return Steadiness(lines: lines).lines.map { $0["unstable"].serialize() + $0["passed"].serialize() }.joined()
            }
            #expect(try entry("k", second: "") == #"["f","u"]true"#)
            #expect(try entry("other", second: "") == #"["u"]false"#)
            #expect(try entry("k", second: #","passed":true"#) == #"["f","u"]true"#)
        }

        @Test func `outages count on from the largest number a line can hold`() throws {
            var steadiness = Steadiness(lines: [try JSON.parse(#"{"name":"stack/alpha","outages":\#(Swift.Int.max)}"#)])
            _ = steadiness.settle(Self.result(.notrun, [Self.network]))
            #expect(steadiness.lines.map { Swift.Int($0["outages"]) } == [.max])
        }

        @Test func `a result without attempts adds no outage`() {
            var steadiness = Steadiness()
            var result = Self.result(.notrun, [])
            result.attempts = nil
            _ = steadiness.settle(result)
            #expect(steadiness.lines.isEmpty)
        }

        @Test func `an alarm names ten repositories and counts the rest`() throws {
            func alarm(_ count: Swift.Int) throws -> Swift.String? {
                Steadiness(lines: try (10..<10 + count).map { try JSON.parse(#"{"name":"p\#($0)","outages":3}"#) }).outage(among: [])
            }
            #expect(try alarm(12)?.hasSuffix(" for p10, p11, p12, p13, p14, p15, p16, p17, p18, p19 and 2 more") == true)
            #expect(try alarm(10)?.hasSuffix("p18, p19") == true)
        }
    }

    extension `Fleet.Sweep.Steadiness Tests` {
        @Test func `a test that one run itself found unstable is kept as such`() throws {
            var steadiness = Steadiness()
            var result = Self.result(.green, [Self.passed])
            result.unstable = ["A/u()"]
            #expect(steadiness.settle(result).unstable == ["A/u()"])
            #expect(steadiness.settle(Self.result(.green, [Self.passed])).unstable == ["A/u()"])
        }

        @Test func `a mark for an unstable test stands alone on a pass, and above the reason of a failure`() {
            let mark = "unstable: A/u() failed and passed on the same content"
            func detail(_ state: Sweep.State) -> Swift.String {
                var result = Self.result(state, [])
                result.detail = "why"
                return result.unstable(["A/u()"]).detail
            }
            #expect(detail(.green) == mark)
            #expect(detail(.red) == "\(mark)\nwhy")
        }
    }
#endif
