#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Summary Tests` {
        typealias Summary = Fleet.Trap.Summary
        typealias Relation = Fleet.Trap.Relation

        static func name(_ name: Swift.String) -> Swift.String? { ["n": "count", "sum": "a+b", "less": "a-b", "five": "5"][name] }

        @Test func `a value of the callee has the name of what the caller hands over, and none where that is a sum or a number`() {
            #expect(Summary.renamed("7", Self.name) == "7")
            #expect(Summary.renamed("n", Self.name) == "count")
            #expect(Summary.renamed("n.size", Self.name) == "count.size")
            #expect(Summary.renamed("m", Self.name) == nil)
            #expect(Summary.renamed("sum", Self.name) == "a+b")
            for key in ["n+1", "n-1", "sum.size", "less.size", "five.size"] { #expect(Summary.renamed(key, Self.name) == nil) }
        }

        @Test func `what makes a function give nil is known only where every such end tells it`() {
            let one = Fleet.Trap.Outcome(absent: true, holds: [.from("n", 1)])
            let two = Fleet.Trap.Outcome(absent: true, holds: [.upTo("n", 9)])
            #expect(Summary.of([one, two], parameters: ["n"], needs: nil).holds == [.from("n", 1), .upTo("n", 9)])
            #expect(Summary.of([one, .init(absent: true)], parameters: ["n"], needs: nil).holds == nil)
            #expect(Summary.of([one, .init()], parameters: ["n"], needs: nil).fails)
            #expect(Summary.of([.init(), .init()], parameters: ["n"], needs: nil).holds == nil)
        }

        @Test func `a comparison of two names or a name and a number is a relation, and no other is`() {
            #expect(Relation.compared("<", "a", "5") == [.upTo("a", 4)])
            #expect(Relation.compared("<", "5", "a") == [.from("a", 6)])
            #expect(Relation.compared(">", "a", "b") == [.below("b", "a")])
            #expect(Relation.compared("==", "a", "b") == [.most("a", "b"), .most("b", "a")])
            #expect(Relation.compared("!=", "a", "b") == [.apart("a", "b")])
            #expect(Relation.compared("!=", "a", "5") == nil)
            #expect(Relation.compared("<", "4", "5") == nil)
            #expect(Relation.compared("~=", "a", "b") == nil)
        }

        @Test func `a relation is told in the caller's names only where each name has one`() {
            #expect(Relation.below("n", "n.size").renamed(Self.name) == .below("count", "count.size"))
            #expect(Relation.most("n", "m").renamed(Self.name) == nil)
            #expect(Relation.apart("m", "n").renamed(Self.name) == nil)
            #expect(Relation.from("n", 3).renamed(Self.name) == .from("count", 3))
            #expect(Relation.upTo("n", 3).renamed(Self.name) == .upTo("count", 3))
        }
    }
#endif
