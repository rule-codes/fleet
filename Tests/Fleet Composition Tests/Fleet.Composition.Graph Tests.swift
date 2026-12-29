#if Command
    import Fleet
    import Testing

    @testable import Fleet_Composition

    @Suite struct `Fleet.Composition.Graph Tests` {
        static func graph(_ edges: [Swift.String: [Swift.String]]) -> Fleet.Composition.Graph {
            .init(`Fleet.Composition Tests`.Test.Unit.graph(edges))
        }

        @Test func `members that reach each other are one component, and a second way to a member changes nothing`() {
            let graph = Self.graph(["a": ["b", "c"], "b": ["d"], "c": ["d"], "d": ["b"], "e": ["a", "d"]])
            #expect(graph.components().map { $0.sorted() } == [["b", "d"], ["c"], ["a"], ["e"]])
        }

        @Test func `a cycle is the shortest one through its member, and a member in none stands alone`() {
            let graph = Self.graph(["a": ["b", "c"], "b": ["d"], "c": ["d"], "d": ["e"], "e": ["a"], "f": ["a"]])
            #expect(graph.cycle(through: "a", within: ["a", "b", "c", "d", "e"]) == ["a", "b", "d", "e", "a"])
            #expect(graph.cycle(through: "f", within: ["a", "f"]) == ["f"])
        }
    }
#endif
