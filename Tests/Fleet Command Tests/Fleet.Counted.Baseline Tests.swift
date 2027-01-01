#if Command && !os(Windows)
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet::Fleet.Counted.Baseline {
        @Suite(.hang) struct Test {
            @Test
            func `what is kept is sorted by target and call, and read back as it was`() throws {
                let baseline = Fleet::Fleet.Counted.Baseline(
                    commit: nil,
                    counts: [
                        .init(target: "B", call: "a()"): .init(count: 1, values: "v"),
                        .init(target: "A", call: "b(_: Int)", labels: "b(_:)"): .init(count: 2, values: "", apart: 1),
                    ],
                    reasons: [.init(target: "B", call: "c()"): "no", .init(target: "A", call: "c()"): "not"]
                )
                #expect(
                    baseline.kept
                        == #"{"counted":[{"target":"A","call":"b(_: Int)","labels":"b(_:)","count":2,"values":"","apart":1},{"target":"B","call":"a()","labels":"a()","count":1,"values":"v"}],"uncounted":[{"target":"A","call":"c()","labels":"c()","reason":"not"},{"target":"B","call":"c()","labels":"c()","reason":"no"}]}"#
                )
                let read = try #require(Fleet::Fleet.Counted.Baseline(kept: baseline.kept, commit: nil))
                #expect(read.counts == baseline.counts)
                #expect(read.reasons == baseline.reasons)
            }

            @Test(
                arguments: [
                    "", "{}", #"{"counted":[]}"#, #"{"uncounted":[]}"#, #"{"counted":[{"target":"A","call":"a()"}],"uncounted":[]}"#,
                    #"{"counted":[{"call":"a()","count":1}],"uncounted":[]}"#, #"{"counted":[{"target":"A","call":"a()","count":1}],"uncounted":[]}"#,
                    #"{"counted":[],"uncounted":[{"target":"A","call":"a()"}]}"#,
                ]
            )
            func `a text that lacks a part is no baseline`(text: Swift.String) {
                #expect(Fleet::Fleet.Counted.Baseline(kept: text, commit: nil) == nil)
            }
        }
    }
#endif
