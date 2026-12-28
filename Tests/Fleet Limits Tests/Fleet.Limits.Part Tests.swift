#if Command
    import Fleet
    import Fleet_Limits
    import Testing

    @Suite struct `Fleet.Limits.Part Tests` {
        @Test func `a part is read from its index and the count, within the count and at most ten`() {
            #expect(Fleet.Limits.Part("2/3") == .init(index: 2, count: 3))
            for text in ["", "2", "0/3", "4/3", "1/11", "a/b", "1/2/3"] { #expect(Fleet.Limits.Part(text) == nil, "\(text)") }
        }

        @Test(arguments: [(0, 0), (1, 0), (0, 2), (3, 2), (1, 11), (-1, -1), (Swift.Int.min, 3)]) func `numbers that name no part make none`(
            index: Int,
            count: Int
        ) {
            #expect(Fleet.Limits.Part(index: index, count: count) == nil)
        }

        @Test func `a part names the last digits of the lines it runs`() throws {
            #expect(try #require(Fleet.Limits.Part("2/3")).arguments == ["--filter", ":[0-9]*[147]:[0-9]+$"])
            #expect(try #require(Fleet.Limits.Part("1/3")).arguments == ["--skip", ":[0-9]*[147]:[0-9]+$", "--skip", ":[0-9]*[258]:[0-9]+$"])
        }

        @Test func `one part of one filters nothing`() throws {
            #expect(try #require(Fleet.Limits.Part(index: 1, count: 1)).arguments == [])
        }

        @Test(arguments: [2, 3, 7, 10]) func `the parts together run each test once, and the first runs one whose name gives no line`(count: Int) throws {
            let tests = (1...40).map { "A_Tests.S/`one: 2`()/A Tests.swift:\($0):6" } + ["A_Tests.Case/testOne"]
            var runs: [String: [Int]] = [:]
            for index in 1...count {
                let arguments = try #require(Fleet.Limits.Part(index: index, count: count)).arguments
                let patterns = try stride(from: 1, to: arguments.count, by: 2).map { try Regex(arguments[$0]) }
                for test in tests {
                    let isNamed = patterns.contains { test.firstMatch(of: $0) != nil }
                    if isNamed == (arguments[0] == "--filter") { runs[test, default: []].append(index) }
                }
            }
            #expect(tests.allSatisfy { runs[$0]?.count == 1 })
            #expect(runs["A_Tests.Case/testOne"] == [1])
        }
    }
#endif
