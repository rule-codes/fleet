#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Reading.renamed Tests` {
        typealias Reading = Fleet.Trap.Reading
        typealias Facts = Fleet.Trap.Facts
        typealias Relation = Fleet.Trap.Relation
        typealias Other = `Fleet.Trap.Reading.requirement Tests`

        static let truth = "$sSbD"

        static func learned(_ node: Fleet.Trap.Node, _ facts: Facts = .init()) -> Facts {
            var facts = facts
            Other.reading().learn(node, true, &facts)
            return facts
        }

        static func ranged(_ sign: Swift.String, _ low: Fleet.Trap.Node, _ high: Fleet.Trap.Node) -> Fleet.Trap.Node {
            Tree.call("contains", truth, on: Tree.pair(low, sign, high, "$sSnySiGD"), [("", Tree.name("a"))])
        }

        @Test func `a position the indices contain is not negative where it is a number, and has no number in a text`() {
            func contains(_ type: Swift.String, _ place: Swift.String) -> Facts {
                Self.learned(Tree.call("contains", Self.truth, on: Tree.member("indices", of: Tree.name("a", type), "", usr: "s:Sa7indices"), [("", Tree.name("i", place))]))
            }
            #expect(contains(Tree.array, Tree.int).ranges["i"]?.low == 0)
            #expect(contains("$sSSD", "$sSS5IndexVD").ranges["i"] == nil)
            #expect(contains("$sSSD", "$sSS5IndexVD").isBelow("i", "a.endIndex"))
        }

        @Test func `two equal values are at most each other, and one that equals a number is that number`() {
            let same = Self.learned(Tree.pair(Tree.name("a"), "==", Tree.name("b"), Self.truth))
            #expect(same.isAtMost("a", "b"))
            #expect(same.isAtMost("b", "a"))
            #expect(Self.learned(Tree.pair(Tree.number(5), "==", Tree.name("b"), Self.truth)).ranges["b"] == .exactly(5))
            #expect(Self.learned(Tree.pair(Tree.name("a"), "==", Tree.number(5), Self.truth)).ranges["a"] == .exactly(5))
        }

        @Test func `a value other than its least one is more than that, and nothing follows from any other number`() {
            var facts = Facts()
            facts.ranges = ["a": .init(0, 9), "b": .init(0, 9)]
            func range(_ other: Fleet.Trap.Node) -> Fleet.Trap.Interval? {
                Self.learned(Tree.pair(Tree.name("a"), "!=", other, Self.truth), facts).ranges["a"]
            }
            #expect(range(Tree.number(0)) == .init(1, 9))
            #expect(range(Tree.number(5)) == .init(0, 9))
            #expect(range(Tree.name("b")) == .init(0, 9))
        }

        @Test func `a value a range contains lies below its end, and may be the end where the range holds it`() {
            #expect(Self.learned(Self.ranged("..<", Tree.name("low"), Tree.name("high"))).isBelow("a", "high"))
            let whole = Self.learned(Self.ranged("...", Tree.name("low"), Tree.name("high")))
            #expect(!whole.isBelow("a", "high"))
            #expect(whole.isAtMost("a", "high"))
            #expect(whole.isAtMost("low", "a"))
        }

        @Test func `a condition is told as relations between the values it names`() {
            func relations(_ node: Fleet.Trap.Node, _ truth: Swift.Bool = true) -> Swift.Set<Relation>? { Other.reading().relations(node, truth, Facts()) }
            func empty(_ type: Swift.String) -> Fleet.Trap.Node { Tree.member("isEmpty", of: Tree.name("a", type), Self.truth, usr: "s:Sa7isEmpty") }
            #expect(relations(empty(Tree.array)) == [.upTo("a.count", 0)])
            #expect(relations(empty(Tree.array), false) == [.from("a.count", 1)])
            #expect(relations(empty("$ss5SliceVySiGD")) == nil)
            let less = Tree.pair(Tree.name("a"), "<", Tree.name("b"), Self.truth)
            #expect(relations(less) == [.below("a", "b")])
            #expect(relations(Tree.call("!", Self.truth, [("", less)])) == [.most("b", "a")])
            #expect(relations(Self.ranged("..<", Tree.number(1), Tree.number(9))) == [.from("a", 1), .upTo("a", 8)])
            #expect(relations(Self.ranged("...", Tree.number(1), Tree.number(9))) == [.from("a", 1), .upTo("a", 9)])
            #expect(relations(Self.ranged("...", Tree.number(1), Tree.number(9)), false) == nil)
        }

        @Test func `a function's answer tells what it holds for, unless it can also give nil`() {
            let call = Tree.call("f", Self.truth, usr: "s:1t1fySbSiF", [("", Tree.name("a"))])
            func relations(_ fails: Swift.Bool, _ truth: Swift.Bool) -> Swift.Set<Relation>? {
                Other.reading("s:1t1fySbSiF", .init(parameters: ["n"], fails: fails, holds: [.from("n", 1)], refuted: [.upTo("n", 0)])).relations(call, truth, Facts())
            }
            #expect(relations(false, true) == [.from("a", 1)])
            #expect(relations(false, false) == [.upTo("a", 0)])
            #expect(relations(true, true) == nil)
        }

        @Test func `each way of a choice ends with what its test shows`() {
            var reading = Other.reading()
            let test = Tree.pair(Tree.name("a"), ">", Tree.number(0), Self.truth)
            reading.conclude(Tree.node("ternary_expr", Tree.int, [("cond_expr", test), ("then_expr", Tree.name("a")), ("else_expr", Tree.number(3))]), Facts())
            #expect(reading.outcomes.map(\.range?.low) == [1, 3])
        }

        @Test func `a function that gives an element shows that the element was there`() {
            var reading = Other.reading()
            reading.parameters = ["a"]
            reading.conclude(Tree.element(Tree.name("a", Tree.array), Tree.number(3)), Facts())
            #expect(reading.outcomes.first?.facts.contains(.from("a.count", 4)) == true)
        }

        @Test func `a value that is written after the end of the function is not the value given`() {
            func key(_ deferred: Swift.Set<Swift.String>) -> Swift.String? {
                var reading = Other.reading()
                reading.deferred = deferred
                reading.conclude(Tree.member("n", of: Tree.name("self", "$s1t1SVD"), usr: "s:1t1SV1nSivp"), Facts())
                return reading.outcomes.first?.key
            }
            #expect(key([]) == "self.n")
            #expect(key(["self.n"]) == nil)
        }

        @Test func `an optional handed on may be nil and shows what it shows where it is not, and one that is wrapped is not nil`() {
            let call = Tree.call("f", "$sSiSgD", usr: "s:1t1fySiSgSiF", [("", Tree.name("a"))])
            var reading = Other.reading("s:1t1fySiSgSiF", .init(parameters: ["n"], fails: true, gives: [.from("n", 1)], holds: [.upTo("n", 0)]))
            reading.parameters = ["a"]
            reading.conclude(call, Facts())
            #expect(reading.outcomes.map(\.absent) == [true, false])
            #expect(reading.outcomes.first?.holds == [.upTo("a", 0)])
            #expect(reading.outcomes.last?.facts == [.from("a", 1)])
            reading.outcomes = []
            reading.conclude(Tree.node("inject_into_optional", "$sSiSgSgD", [("sub_expr", call)]), Facts())
            #expect(reading.outcomes.map(\.absent) == [false])
        }

        @Test func `a call with fewer values than names has none for the last name`() {
            let summary = Fleet.Trap.Summary(parameters: ["n", "m"])
            #expect(Other.reading().argument(of: Tree.call("f", Tree.int, [("", Tree.name("a"))]), named: "m", summary) == nil)
        }

        @Test func `a value made from a number counts as one, and one made from a text does not`() {
            func counts(_ type: Swift.String) -> Swift.Bool {
                let call = Tree.call("f", "$s1t3RowVD", usr: "s:1t1fyAA3RowVSiF", [("", Tree.name("a", type))])
                return Other.reading("s:1t1fyAA3RowVSiF", .init(parameters: ["n"], key: "n")).counts(call, Facts())
            }
            #expect(counts(Tree.int))
            #expect(!counts("$sSSD"))
        }
    }
#endif
