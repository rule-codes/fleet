#if Command
    import Test
    import Test_Apple_Stream
    import Fleet
    import Fleet_Limits
    import Testing

    @Suite struct `Fleet.Limits.Finding Tests` {
        private static let test = Test::Test.Apple.Stream.Function(id: "A.one(_:)/A Tests.swift:3:6", name: "one(_:)", place: .init(source: "Tests/A Tests/A.swift", line: 3))

        @Test func `a test that is slow says its time, and one that waits says both`() {
            #expect(
                Fleet.Limits.Finding(Self.test, .slow(.milliseconds(250))).description
                    == "T2\tone(_:)\tTests/A Tests/A.swift:3\tuses 250 ms of processor time, over the limit of 200 ms: test a smaller case"
            )
            #expect(
                Fleet.Limits.Finding(Self.test, .waits(wall: .milliseconds(300), processor: .milliseconds(9))).advice
                    == "takes 300 ms and computes for 9 ms of it, so it waits: let the test advance a Clock.Test instead of waiting"
            )
        }

        @Test func `a package is over its limit only past one second`() {
            #expect(Fleet.Limits.Finding.package("shop", processor: .seconds(1)) == nil)
            #expect(
                Fleet.Limits.Finding.package("shop", processor: .milliseconds(1001))?.description
                    == "T1\tshop\t-\tits tests use 1001 ms of processor time, over the limit of 1000 ms: make the slowest tests smaller"
            )
        }

        @Test func `a runner that never ends is named by the test that ran, or by its target`() {
            #expect(
                Fleet.Limits.Finding.runaway("A Tests", running: Self.test, after: 60).description
                    == "T3\tone(_:)\tTests/A Tests/A.swift:3\twas stopped after 60 s of processor time: find what never ends"
            )
            #expect(Fleet.Limits.Finding.runaway("A Tests", running: nil, after: 60).subject == "A Tests")
        }

        @Test func `a test's own name is all its pattern matches`() throws {
            let pattern = try Regex(Self.test.filter)
            #expect("A.one(_:)/A Tests.swift:3:6".wholeMatch(of: pattern) != nil)
            #expect("A.one(_:)/A Tests.swift:3:61".firstMatch(of: pattern) == nil)
            #expect("A.one(_:)/A Testsxswift:3:6".firstMatch(of: pattern) == nil)
        }
    }
#endif
