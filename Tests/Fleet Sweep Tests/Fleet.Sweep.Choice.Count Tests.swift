#if Command
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Choice.Count Tests` {
        let heads = ["a": "1", "b": "2", "c": "3"]
        let dependencies = ["a": ["b"], "b": ["c", "a"], "c": ["b", "x"]]

        func count(_ state: JSON = .null, only: [Swift.String] = [], under kinds: [Swift.String] = ["hops"]) -> Fleet.Sweep.Choice.Count {
            .init(heads: heads, names: ["a", "b", "d"], dependencies: dependencies, state: state, toolchain: "6.4", only: only, under: kinds)
        }

        @Test func `the key of a count holds the head of the repository and of everything beneath it`() {
            let counted = count()
            #expect(counted.keys["a"] == "6.4 1 \(Fleet.Sweep.Choice.Count.digest("b@2 c@3 x@"))")
            #expect(counted.keys["b"] == "6.4 2 \(Fleet.Sweep.Choice.Count.digest("a@1 c@3 x@"))")
            #expect(counted.keys["d"] == "6.4  \(Fleet.Sweep.Choice.Count.digest(""))")
            #expect(counted.owed == ["a", "b", "d"])
        }

        @Test func `a repository is owed while one of its kinds was not counted at its key`() throws {
            let keys = count().keys
            let a = try #require(keys["a"])
            let b = try #require(keys["b"])
            let state = JSON.object([("hops", .object([("a", .string(a)), ("b", .string(b))])), ("hidden", .object([("a", .string(a))]))])
            #expect(count(state).owed == ["d"])
            #expect(count(state, under: ["hops", "hidden"]).owed == ["b", "d"])
            #expect(count(state, only: ["a"]).owed == ["a"])
        }

        @Test func `the workflow reads the shards and the key of each owed repository`() throws {
            let counted = count(only: ["b"])
            let key = try #require(counted.keys["b"])
            #expect(counted.json.serialize() == "{\"shards\":[[\"b\"]],\"keys\":{\"b\":\"\(key)\"}}")
        }
    }
#endif
