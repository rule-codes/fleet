#if Command
    import Test
    import Test_Apple_Stream
    import Fleet
    import Fleet_Limits
    import JSON
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Coverage+late Tests` {
        static func stream(_ messages: [Swift.String]) throws -> Test::Test.Apple.Stream {
            let test = try JSON.parse(
                #"{"kind":"test","payload":{"id":"A.one()/A Tests.swift:3:6","kind":"function","name":"one()","#
                    + #""sourceLocation":{"_filePath":"/kit/Tests/A Tests.swift","line":3}},"version":0}"#
            )
            let issues = try messages.map { text in
                try JSON.parse(
                    #"{"kind":"event","payload":{"kind":"issueRecorded","testID":"A.one()/A Tests.swift:3:6","#
                        + #""issue":{"isKnown":false,"severity":"error"},"messages":[{"text":"\#(text)"}],"instant":{"absolute":1}},"version":0}"#
                )
            }
            return .init([test] + issues, root: "/kit")
        }

        @Test func `tests that failed only by their time limit run again, two at a time and then alone`() throws {
            let late = try Self.stream(["Time limit was exceeded: 60.000 seconds"])
            let first = try #require(Fleet.Application.Coverage.again(late, after: 4))
            #expect(first.width == 2)
            #expect(first.selected == ["--filter", #"^A\.one\(\)\/A Tests\.swift:3:6$"#])
            #expect(Fleet.Application.Coverage.again(late, after: 2)?.width == 1)
            #expect(Fleet.Application.Coverage.again(late, after: 1) == nil)
        }

        @Test func `a test that failed otherwise too leaves the run failed`() throws {
            let wrong = try Self.stream(["Time limit was exceeded: 60.000 seconds", "Expectation failed: false"])
            #expect(Fleet.Application.Coverage.again(wrong, after: 4) == nil)
            #expect(Fleet.Application.Coverage.again(try Self.stream([]), after: 4) == nil)
        }
    }
#endif
