#if Command
    import Rule
    import Testing

    @testable import Rule_Command

    extension Rule.Application.Sweep.Head {
        @Suite struct Test {
            @Test
            func `a head names its commit, and one that is no commit is refused with the repository's name`() throws {
                let sha = Swift.String(repeating: "a", count: 40)
                #expect("\(try Rule.Application.Sweep.Head(sha: sha).commit(of: "json"))" == sha)
                #expect(Rule.Application.Sweep.Head(sha: sha).owner == "rule-codes")
                let refused = #expect(throws: Rule.Error.self) { try Rule.Application.Sweep.Head(sha: "main").commit(of: "json") }
                #expect(refused.map { "\($0)".contains("heads.json gives no commit of json") } == true)
            }
        }
    }
#endif
