#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Allocations.Upstream Tests` {
        @Test
        func `an original that cannot be had names no commit, and stays so when narrowed`() throws {
            let upstream = Fleet.Application.Allocations.Upstream.unavailable(.init(commit: nil, unavailable: "no original"))
            #expect(upstream.commit == nil)
            guard case .unavailable(let baseline) = upstream.narrowed(to: []) else {
                Issue.record("narrowing made an original out of none")
                return
            }
            #expect(baseline.unavailable == "no original")
        }

        @Test
        func `an original with no part counted names its commit`() {
            let commit = Swift.String(repeating: "a", count: 40)
            let source = Fleet.Application.Allocations.Source(package: "kit", traits: [], support: [], checkout: nil)
            let upstream = Fleet.Application.Allocations.Upstream.fetched(.init(commit: commit, name: "kit", source: source, countings: []))
            let baseline = upstream.joined([])
            #expect(baseline.commit.map { "\($0)" } == commit)
            #expect(baseline.unavailable == nil)
        }
    }
#endif
