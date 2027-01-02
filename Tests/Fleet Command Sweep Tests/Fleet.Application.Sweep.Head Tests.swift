#if Command
    import Fleet
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Head {
        @Suite(.instance) struct Test {
            @Test
            func `a head names its commit, and one that is no commit is refused with the repository's name`() throws {
                let sha = Swift.String(repeating: "a", count: 40)
                #expect("\(try Fleet.Application.Sweep.Head(sha: sha).commit(of: "json"))" == sha)
                #expect(Fleet.Application.Sweep.Head(sha: sha).owner == "rule-codes")
                let refused = #expect(throws: Fleet.Error.self) { try Fleet.Application.Sweep.Head(sha: "main").commit(of: "json") }
                #expect(refused.map { "\($0)".contains("heads.json gives no commit of json") } == true)
            }
        }
    }
#endif
