#if Command && !os(Windows)
    import Fleet
    import Fleet_Counted
    import Testing

    @testable import Fleet_Command

    extension Fleet::Fleet.Counted.Baseline {
        @Suite(.timeLimit(.minutes(5))) struct Test {
            @Test
            func `what is kept is sorted by target and call, and read back as it was`() throws {
                let baseline = Fleet::Fleet.Counted.Baseline(
                    commit: nil,
                    counts: [.init(target: "B", call: "a()"): 1, .init(target: "A", call: "b()"): 2, .init(target: "A", call: "a()"): 3],
                    reasons: [.init(target: "B", call: "c()"): "no", .init(target: "A", call: "c()"): "not"]
                )
                #expect(
                    baseline.kept
                        == #"{"counted":[{"target":"A","call":"a()","count":3},{"target":"A","call":"b()","count":2},{"target":"B","call":"a()","count":1}],"uncounted":[{"target":"A","call":"c()","reason":"not"},{"target":"B","call":"c()","reason":"no"}]}"#
                )
                let read = try #require(Fleet::Fleet.Counted.Baseline(kept: baseline.kept, commit: nil))
                #expect(read.counts == baseline.counts)
                #expect(read.reasons == baseline.reasons)
            }

            @Test(
                arguments: [
                    "", "{}", #"{"counted":[]}"#, #"{"uncounted":[]}"#, #"{"counted":[{"target":"A","call":"a()"}],"uncounted":[]}"#,
                    #"{"counted":[{"call":"a()","count":1}],"uncounted":[]}"#, #"{"counted":[],"uncounted":[{"target":"A","call":"a()"}]}"#,
                ]
            )
            func `a text that lacks a part is no baseline`(text: Swift.String) {
                #expect(Fleet::Fleet.Counted.Baseline(kept: text, commit: nil) == nil)
            }
        }
    }
#endif
