#if Command
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Choice Tests` {
        @Test func `only the asked repositories are owed, whatever they were read with`() throws {
            let state = try JSON.parse(#"{"heads": {"a": "1", "b": "2"}, "lint": {"a": "1 r", "b": "2 r"}}"#)
            let choice = Fleet.Sweep.Choice(heads: ["a": "1", "b": "2"], names: ["a", "b"], state: state, identity: "r", only: ["b"])
            #expect(choice.owed == ["b"])
            #expect(choice.shards == [["b"]])
        }

        @Test func `names are shared out one by one over at most so many shards`() {
            let names = (0..<7).map { "n\($0)" }
            #expect(Fleet.Sweep.Choice.shards(names, of: 3) == [["n0", "n3", "n6"], ["n1", "n4"], ["n2", "n5"]])
            #expect(Fleet.Sweep.Choice.shards(names, of: 3, at: 2) == [["n0", "n2", "n4", "n6"], ["n1", "n3", "n5"]])
            #expect(Fleet.Sweep.Choice.shards(names, of: 7) == [names])
            #expect(Fleet.Sweep.Choice.shards([]) == [])
            #expect(Fleet.Sweep.Choice.shards(names, of: 0) == [names])
            #expect(Fleet.Sweep.Choice.shards(names, at: 0) == [])
            #expect(Fleet.Sweep.Choice.checks((0..<21).map { "n\($0)" }).map(\.count) == [6, 5, 5, 5])
            #expect(Fleet.Sweep.Choice.checks((0..<3000).map { "n\($0)" }).count == 256)
        }

        @Test func `a sweep after a push reaches each dependent once, also in a loop`() throws {
            let state = try JSON.parse(#"{"heads": {"a": "1", "b": "1", "c": "1"}}"#)
            let tested = Fleet.Sweep.Choice.Tested(
                heads: ["a": "2", "b": "1", "c": "1"],
                names: ["a", "b", "c"],
                dependencies: ["a": ["b"], "b": ["a"], "c": []],
                state: state
            )
            #expect(tested.names == ["a", "b"])
        }
    }
#endif
