#if Command
    import Fleet
    import Fleet_Repository_Policy
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Repository.Policy.Baseline Tests` {
        private func row(_ kind: Swift.String, baseline: Swift.String?) throws -> Fleet.Inventory.Row {
            .init(repository: try #require(Fleet.Repository.Slug("rule-forks/kit")), kind: kind, baseline: baseline)
        }

        @Test
        func `a fork that states no baseline is a finding`() throws {
            #expect(Fleet.Repository.Policy.Baseline.finding(in: try row("fork", baseline: nil)) != nil)
            #expect(Fleet.Repository.Policy.Baseline.finding(in: try row("fork", baseline: "")) != nil)
        }

        @Test
        func `a fork whose matched version has no baseline is a finding that names the version`() throws {
            let row = Fleet.Inventory.Row(repository: try #require(Fleet.Repository.Slug("rule-forks/kit")), kind: "fork", matches: "6.1.0")
            #expect(Fleet.Repository.Policy.Baseline.finding(in: row)?.contains("6.1.0") == true)
        }

        @Test
        func `a fork with its baseline, and a package that is no fork, give none`() throws {
            #expect(Fleet.Repository.Policy.Baseline.finding(in: try row("fork", baseline: "82440fa0a8b1c381a6d1e8e0fc7bbba53ec63204")) == nil)
            #expect(Fleet.Repository.Policy.Baseline.finding(in: try row("product", baseline: nil)) == nil)
        }
    }
#endif
