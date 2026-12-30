#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Reading.requirement Tests` {
        typealias Reading = Fleet.Trap.Reading
        typealias Facts = Fleet.Trap.Facts
        typealias Interval = Fleet.Trap.Interval

        static func open(_ names: Swift.String...) -> Facts {
            var facts = Facts()
            for name in names { facts.open[name] = name }
            return facts
        }

        static func reading(_ index: Fleet.Trap.Index = .init()) -> Reading { .init(index: index) }

        static func reading(_ usr: Swift.String, _ summary: Fleet.Trap.Summary) -> Reading {
            var index = Fleet.Trap.Index()
            index.summaries[usr] = summary
            return .init(index: index)
        }

        @Test func `code without a position in the file is no place, and one a catch takes shows no way in`() {
            var reading = Self.reading()
            reading.add(.cast, Fleet.Trap.Node(kind: "forced_checked_cast_expr"), "none", shown: ["a"])
            #expect(reading.found.isEmpty)
            reading.add(.cast, Tree.node("forced_checked_cast_expr"), "one", shown: ["a"])
            reading.caught = true
            reading.add(.cast, Tree.node("forced_checked_cast_expr"), "two", shown: ["a"])
            #expect(reading.found.map(\.shown) == [["a"], nil])
        }

        @Test func `what the compiler prints without its parts is read as nothing`() {
            var reading = Self.reading()
            var facts = Facts()
            #expect(Reading.bare(Tree.node("paren_expr")).kind == "paren_expr")
            #expect(reading.key(Tree.node("declref_expr", Tree.int), facts) == nil)
            #expect(Reading.labels(Tree.node("call_expr")).isEmpty)
            for kind in ["declref_expr", "force_value_expr", "subscript_expr"] {
                #expect(reading.value(Tree.node(kind, Tree.int), &facts) == nil)
            }
            #expect(reading.found.isEmpty)
            #expect(reading.calls.isEmpty)
        }

        @Test func `a subscript the compiler names no declaration for is a place, and a value that may be nil is one with no way in`() {
            var reading = Self.reading()
            var facts = Facts()
            reading.value(Tree.node("subscript_expr", Tree.int, [("base", Tree.name("a"))]), &facts)
            reading.value(Tree.node("force_value_expr", Tree.int, [("sub_expr", Tree.name("a", "$sSiSgD"))]), &facts)
            #expect(reading.found.map(\.kind) == [.unseen, .unwrap])
            #expect(reading.found.map(\.shown) == [nil, nil])
        }

        @Test func `a member that gives a value the base keeps has the name of that value`() {
            let reading = Self.reading("s:1t1SV4sizeSivp", .init(key: "self.first"))
            #expect(reading.key(Tree.member("size", of: Tree.name("a", "$s1t1SVD"), usr: "s:1t1SV4sizeSivp"), Facts()) == "a.first")
            #expect(reading.key(Tree.member("size", of: Tree.name("a", "$s1t1SVD"), usr: "s:1t1SV4widthSivp"), Facts()) == "a.size")
        }

        @Test func `a search in a text's bytes or in a part of a collection is a search in the whole`() {
            let reading = Self.reading()
            let text = Tree.name("text", "$sSSD")
            for view in ["utf8", "utf16", "unicodeScalars"] {
                #expect(reading.searched(Tree.member(view, of: text, "$sSS8UTF8ViewVD"), Facts()) == "text")
            }
            #expect(reading.searched(Tree.member("lines", of: text, "$sSS8UTF8ViewVD"), Facts()) == "text.lines")
            for sign in ["..<", "..."] {
                #expect(reading.searched(Tree.element(text, Tree.pair(Tree.name("a"), sign, Tree.name("b"))), Facts()) == "text")
            }
            #expect(reading.searched(Tree.element(text, Tree.pair(Tree.name("a"), "+", Tree.name("b"))), Facts()) == nil)
        }

        @Test func `an assignment to two names changes both, and one to a computed value changes the whole`() {
            var index = Fleet.Trap.Index()
            index.declarations["s:1t1SV4sizeSivp"] = .init(usr: "s:1t1SV4sizeSivp", name: "size", module: "t", own: true)
            let a = Tree.name("a", "$s1t1SVD")
            func changed(_ target: Fleet.Trap.Node, _ index: Fleet.Trap.Index) -> Swift.Set<Swift.String> {
                Self.reading(index).changed(Tree.node("assign_expr", [("dest", target)]))
            }
            #expect(changed(Tree.node("tuple_expr", [("elements", a), ("elements", Tree.name("b"))]), index) == ["a", "b"])
            let size = Tree.member("size", of: a, usr: "s:1t1SV4sizeSivp")
            #expect(changed(size, index) == ["a", "a.size", "a.size()"])
            index.stored = ["s:1t1SV4sizeSivp"]
            #expect(changed(size, index) == ["a.size"])
        }

        @Test func `a value of the caller's is followed through a name for it, and not past a bound on that name`() {
            let reading = Self.reading()
            var facts = Self.open("a")
            facts.made["b"] = Tree.name("a")
            #expect(reading.open(Tree.name("b"), facts) == ["a"])
            #expect(reading.open(Tree.name("c"), facts) == nil)
            #expect(reading.reach(Tree.name("b"), facts)?.high == Interval.of(type: Tree.int)?.high)
            facts.limits["b", default: .init()].high = true
            #expect(reading.open(Tree.name("b"), facts) == nil)
            #expect(reading.reach(Tree.name("b"), facts)?.high == nil)
            #expect(reading.reach(Tree.name("b"), facts)?.low == Interval.of(type: Tree.int)?.low)
        }

        @Test func `a requirement of a generic self is the caller's own value, also in an initializer`() {
            var reading = Self.reading()
            let count = Tree.member("count", of: Tree.name("self", "$sxD"), usr: "s:Sl5countSivp")
            #expect(reading.source(count, Facts())?.key == "self.count")
            reading.making = true
            #expect(reading.source(count, Facts())?.key == "self.count")
            var index = Fleet.Trap.Index()
            index.free = ["s:1t1SV4sizeSivp"]
            reading = Self.reading(index)
            let size = Tree.member("size", of: Tree.name("self", "$s1t1SVD"), usr: "s:1t1SV4sizeSivp")
            #expect(reading.source(size, Facts())?.key == "self.size")
            reading.making = true
            #expect(reading.source(size, Facts()) == nil)
        }

        @Test func `a value handed through a function reaches what the function lets through`() {
            let call = Tree.call("low", usr: "s:1t3lowyS2iF", [("", Tree.name("a"))])
            let whole = Self.reading("s:1t3lowyS2iF", .init(parameters: ["n"], key: "n")).reach(call, Self.open("a"))
            #expect(whole?.high == Interval.of(type: Tree.int)?.high)
            #expect(whole?.roots == ["a"])
            let part = Self.reading("s:1t3lowyS2iF", .init(parameters: ["n"], range: .init(0, 9), key: "n")).reach(call, Self.open("a"))
            #expect(part?.high == 9)
            #expect(part?.low == 0)
        }

        @Test func `a conversion of the bits reaches every value only where the value it takes is not bounded`() {
            let reading = Self.reading()
            var facts = Self.open("a")
            let bits = Tree.call("init", "$ss5UInt8VD", [("truncatingIfNeeded", Tree.name("a"))])
            #expect(reading.reach(bits, facts)?.high == 255)
            #expect(reading.reach(Tree.call("init", "$ss5UInt8VD", [("other", Tree.name("a"))]), facts) == nil)
            facts.limits["a", default: .init()].high = true
            #expect(reading.reach(bits, facts) == nil)
        }

        @Test func `a name stands for a value where the function's own parameter or receiver does`() {
            let summary = Fleet.Trap.Summary(parameters: ["n"], key: "self.first")
            let reading = Self.reading("s:1t1SV1fyS2iF", summary)
            let taken = Tree.call("f", usr: "s:1t1SV1fyS2iF", on: Tree.name("a", "$s1t1SVD"), [("", Tree.name("b"))])
            let named = reading.summary(of: taken, Facts())?.name
            #expect(named?("self") == "a")
            #expect(named?("n") == "b")
            #expect(named?("m") == nil)
            #expect(reading.carried(taken, Facts())?.argument.reference?.name == "a")
            #expect(reading.argument(of: taken, named: "n.count", summary)?.reference?.name == "b")
            #expect(reading.argument(of: taken, named: "m", summary) == nil)
            let fixed = Tree.call("f", usr: "s:1t1SV1fyS2iF", on: Tree.node("type_expr", "$s1t1SVmD"), [("", Tree.name("b"))])
            #expect(reading.summary(of: fixed, Facts())?.name("self") == nil)
        }

        @Test func `a call that cannot give nil asks nothing, and one whose condition names an unknown value tells nothing`() {
            let call = Tree.call("f", "$sSiSgD", usr: "s:1t1fySiSgSiF", [("", Tree.name("a"))])
            #expect(Self.reading("s:1t1fySiSgSiF", .init(parameters: ["n"])).present(call, Facts()) == [])
            #expect(Self.reading("s:1t1fySiSgSiF", .init(parameters: ["n"], fails: true, holds: [.from("n", 1)])).present(call, Facts()) == [.from("a", 1)])
            #expect(Self.reading("s:1t1fySiSgSiF", .init(parameters: ["n"], fails: true, holds: [.from("n", 1), .from("m", 1)])).present(call, Facts()) == nil)
        }

        @Test func `a number that converts lies in the type, and nothing is known of one without a name`() {
            func exactly(_ value: Fleet.Trap.Node) -> Swift.Set<Fleet.Trap.Relation>? {
                Self.reading().present(Tree.call("init", "$ss5UInt8VSgD", [("exactly", value)]), Facts())
            }
            #expect(exactly(Tree.name("a")) == [.from("a", 0), .upTo("a", 255)])
            #expect(exactly(Tree.pair(Tree.name("a"), "*", Tree.number(2))) == nil)
        }

        @Test func `an element read shows how long the collection is, and one before the start shows nothing`() {
            let reading = Self.reading()
            let array = Tree.name("a", Tree.array)
            #expect(reading.within(array, [Tree.number(3)], Facts()) == [.from("a.count", 4)])
            #expect(reading.within(array, [Tree.number(-1)], Facts()) == nil)
            #expect(reading.within(array, [Tree.name("i")], Facts()) == [.from("i", 0), .below("i", "a.count")])
        }

        @Test func `a call in which the type hands itself on must keep the type's bounds`() {
            let cap = Fleet.Trap.Index.Cap(owner: "s:1t1SV", name: "place", low: "low", high: "high", relation: .most("self.place", "self.row.count"))
            var index = Fleet.Trap.Index()
            index.bodied = ["s:1t1fyyF"]
            func broken(_ receiver: Fleet.Trap.Node?, _ arguments: [Fleet.Trap.Node], capped: [Fleet.Trap.Index.Cap], _ facts: Facts = .init()) -> Swift.Set<Swift.String> {
                var reading = Self.reading(index)
                reading.capped = capped
                reading.pass(Tree.node("call_expr"), "f", ["s:1t1fyyF"], arguments, receiver, facts, 0, 1)
                return reading.broken
            }
            let own = Tree.name("self", "$s1t1SVD")
            #expect(broken(own, [], capped: [cap]) == ["place"])
            #expect(broken(nil, [own], capped: [cap]) == ["place"])
            #expect(broken(Tree.name("a"), [Tree.name("b")], capped: [cap]).isEmpty)
            #expect(broken(own, [], capped: []).isEmpty)
            var facts = Facts()
            facts.take(cap.relation)
            #expect(broken(own, [], capped: [cap], facts).isEmpty)
        }

        @Test func `what a function asks of its type is not known for a call on the type itself`() {
            var index = Fleet.Trap.Index()
            index.bodied = ["s:1t1fyyF"]
            index.summaries["s:1t1fyyF"] = .init(needs: [.from("self.count", 1)])
            func needs(_ receiver: Fleet.Trap.Node) -> Swift.Set<Fleet.Trap.Relation>? {
                var reading = Self.reading(index)
                reading.parameters = ["a"]
                reading.pass(Tree.node("call_expr"), "f", ["s:1t1fyyF"], [], receiver, Facts(), 0, 1)
                return reading.calls.first?.needs
            }
            #expect(needs(Tree.name("a", Tree.array)) == [.from("a.count", 1)])
            #expect(needs(Tree.node("type_expr", "$sSaySiGmD")) == nil)
        }

        @Test func `a function the caller hands over is followed through a name, an optional and a kept value`() {
            var index = Fleet.Trap.Index()
            index.handed = ["s:1t1SV4bodyyycvp"]
            let reading = Self.reading(index)
            var facts = Self.open("f")
            facts.made["g"] = Tree.name("f")
            #expect(reading.handed(Tree.name("g"), facts) == [])
            #expect(reading.handed(Tree.name("h"), facts) == nil)
            #expect(reading.handed(Tree.node("bind_optional_expr", [("sub_expr", Tree.name("f"))]), facts) == [])
            #expect(reading.handed(Tree.member("body", of: Tree.name("a"), usr: "s:1t1SV4bodyyycvp"), facts) == [])
            #expect(reading.handed(Tree.member("other", of: Tree.name("a"), usr: "s:1t1SV5otheryycvp"), facts) == nil)
            #expect(reading.thrown(Tree.node("force_try_expr", [("sub_expr", Tree.name("f"))]), facts) == nil)
        }

        @Test func `a requirement is a member of a protocol of the standard library`() {
            #expect(Reading.requirement("s:Sl5countSivp"))
            #expect(Reading.requirement("s:s17FixedWidthIntegerP3maxxvpZ"))
            #expect(!Reading.requirement("s:s17FixedWidthIntegerPsE3maxxvpZ"))
            #expect(!Reading.requirement("s:s99FixedWidth"))
            #expect(!Reading.requirement("c:@F@abs"))
            #expect(!Reading.requirement("s:1t1fyyF"))
        }

        @Test func `the end of a collection is its own first or last position`() {
            let a = Tree.name("a", Tree.array)
            #expect(Reading.edge(Tree.member("endIndex", of: a), of: a))
            #expect(!Reading.edge(Tree.member("endIndex", of: Tree.name("b", Tree.array)), of: a))
            #expect(!Reading.edge(Tree.member("count", of: a), of: a))
            #expect(!Reading.edge(Tree.name("i"), of: a))
        }

        @Test func `a value is plain where only names, numbers and the library make it`() {
            #expect(Reading.plain(Tree.member("count", of: Tree.name("a"))))
            #expect(!Reading.plain(Tree.node("member_ref_expr", Tree.int)))
            #expect(Reading.plain(Tree.pair(Tree.name("a"), "+", Tree.number(1))))
            #expect(!Reading.plain(Tree.call("f", usr: "s:1t1fSiyF")))
        }

        @Test func `only the second part of a sum with its overflow tells whether it overflowed`() {
            let sum = Tree.call("addingReportingOverflow", "$sSi12partialValue_Sb8overflowtD", on: Tree.name("a"), [("", Tree.name("b"))])
            func part(_ number: Swift.String) -> Swift.Set<Swift.String>? {
                Self.reading().overflowing(Tree.node("tuple_element_expr", "$sSbD", texts: ["field #": number], [("base", sum)]), Self.open("a", "b"))
            }
            #expect(part("1") == ["a", "b"])
            #expect(part("0") == nil)
        }

        @Test func `a case of what the caller hands over opens the values in it, and a case of anything else closes the way in`() {
            func matched(_ subject: Fleet.Trap.Node?, making: Swift.Bool = false, changing: Swift.Set<Swift.String> = [], _ facts: Facts) -> Facts {
                var reading = Self.reading()
                reading.making = making
                reading.changing = changing
                var facts = facts
                reading.match(subject, [Tree.node("case_label_item", [("pattern", Tree.named("n"))]), Tree.node("case_label_item")], &facts)
                return facts
            }
            let own = Tree.name("self", "$s1t1EOD")
            #expect(matched(own, Facts()).open == ["n": "self.n"])
            #expect(matched(own, Facts()).path == ["self"])
            #expect(matched(Tree.name("a"), Self.open("a")).open["n"] == "a.n")
            var tested = Facts()
            tested.limits["self", default: .init()].tested = true
            for facts in [matched(own, making: true, Facts()), matched(own, changing: ["self"], Facts()), matched(own, tested), matched(Tree.name("a"), Self.open("n"))] {
                #expect(facts.open.isEmpty)
                #expect(facts.path == nil)
            }
            #expect(matched(nil, Self.open("n")).open == ["n": "n"])
        }

        @Test func `a call needs nothing of a value whose type keeps what the function asks`() {
            var index = Fleet.Trap.Index()
            index.bodied = ["s:1t1fyyF"]
            func needs(_ asked: Swift.Set<Fleet.Trap.Relation>, _ argument: Fleet.Trap.Node) -> Swift.Set<Fleet.Trap.Relation>? {
                index.summaries["s:1t1fyyF"] = .init(parameters: ["n"], needs: asked)
                var reading = Self.reading(index)
                reading.parameters = ["a"]
                reading.pass(Tree.node("call_expr"), "f", ["s:1t1fyyF"], [argument], nil, Facts(), 0, 1)
                return reading.calls.first?.needs
            }
            let byte = Tree.name("a", "$ss5UInt8VD")
            #expect(needs([.from("n", 0), .upTo("n", 255)], byte) == [])
            #expect(needs([.from("n", 1), .upTo("n", 254)], byte) == [.from("a", 1), .upTo("a", 254)])
            #expect(needs([.from("n", 5)], Tree.number(5)) == [])
            #expect(needs([.from("m", 5)], byte) == nil)
        }

        @Test func `a call tells which of the caller's values were tested before it, in the caller's names`() {
            var reading = Self.reading()
            var facts = Facts()
            facts.open["v"] = "a"
            for name in ["v.size", "b.size"] { facts.limits[name, default: .init()].tested = true }
            facts.limits["c"] = .init()
            reading.pass(Tree.node("call_expr"), "f", [], [], nil, facts, 0, 1)
            #expect(reading.calls.first?.tested == ["a.size", "b.size"])
        }

        @Test func `a product of the widest numbers can overflow where the caller gives both`() {
            let type = "$ss6Int128VD"
            func roots(_ facts: Facts) -> Swift.Set<Swift.String>? {
                Self.reading().overflow("*", Tree.name("a", type), Tree.name("b", type), Interval.of(type: type), facts)
            }
            #expect(roots(Self.open("a", "b")) == ["a", "b"])
            #expect(roots(Self.open("a")) == nil)
        }

        @Test func `a name bound anew is no longer the value it was`() {
            var facts = Self.open("v")
            Self.reading().take(Tree.named("v"), from: Tree.call("f", usr: "s:1t1fSiyF"), Facts(), &facts)
            #expect(facts.open.isEmpty)
        }

        @Test func `a conversion gives nil only where the caller's number can lie outside the type`() {
            func vanishes(_ label: Swift.String, _ type: Swift.String, _ value: Swift.String) -> Swift.Set<Swift.String>? {
                Self.reading().vanishes(Tree.call("init", type, [(label, Tree.name("a", value))]), Self.open("a"))
            }
            #expect(vanishes("exactly", "$ss5UInt8VSgD", Tree.int) == ["a"])
            #expect(vanishes("exactly", "$sSiSgD", "$ss5UInt8VD") == nil)
            #expect(vanishes("clamping", "$ss5UInt8VD", Tree.int) == nil)
        }

        @Test func `a loop over a sequence of no known type calls nothing`() {
            var reading = Self.reading()
            for type in [Tree.array, "$sxD"] { reading.traverse(Tree.node("for_each_stmt"), Tree.name("a", type), Facts()) }
            #expect(reading.calls.isEmpty)
        }

        @Test func `a known member of the standard library has the values it can have`() {
            let reading = Self.reading()
            func property(_ name: Swift.String, _ usr: Swift.String = "s:Sa5countSivp", of base: Fleet.Trap.Node = Tree.name("a", Tree.array)) -> Interval? {
                reading.property(Tree.member(name, of: base, usr: usr), name, usr)
            }
            #expect(property("bitWidth", "s:Sz8bitWidthSivp")?.low == 0)
            #expect(property("bitWidth", "s:s17FixedWidthIntegerP8bitWidthSivpZ")?.low == 1)
            #expect(property("capacity") == .count)
            #expect(property("size") == .count)
            #expect(property("min") == Interval.of(type: Tree.int).map { .exactly($0.low) })
            #expect(property("max") == Interval.of(type: Tree.int).map { .exactly($0.high) })
            #expect(property("stride") == .init(1, Interval.bound))
            #expect(property("alignment") == .init(1, Interval.bound))
            #expect(property("hashValue") == nil)
            #expect(property("count", "s:1t1SV5countSivp") == nil)
            #expect(reading.property(Tree.node("member_ref_expr", Tree.int), "count", "s:Sa5countSivp") == nil)
        }

        @Test func `a fixed array's size stands in the name of its type`() {
            #expect(Reading.size("$ss11InlineArrayVy$_SiGD") == 0)
            #expect(Reading.size("$ss11InlineArrayVy$2_SiGD") == 3)
            #expect(Reading.size(Tree.array) == nil)
        }

        @Test func `a fixed array of a size the caller gives is named for that size`() {
            #expect(Reading.fixed("$ss11InlineArrayVyxq_GD") == "#x.count")
            #expect(Reading.fixed("$ss11InlineArrayVyq_xGD") == "#q_.count")
            #expect(Reading.fixed("$ss11InlineArrayVyqd__xGD") == "#qd__.count")
            #expect(Reading.fixed("$ss11InlineArrayVyqd_0_xGD") == "#qd_0_.count")
            #expect(Reading.fixed("$ss11InlineArrayVy$2_SiGD") == "#$2_.count")
            for type in ["$ss11InlineArrayVySiGD", "$ss11InlineArrayVyq", Tree.array] { #expect(Reading.fixed(type) == nil) }
        }

        @Test func `the first position of a repeated value or a part of a buffer is not negative, and of another part it may be`() {
            func start(_ type: Swift.String) -> Interval? {
                Self.reading().property(Tree.member("startIndex", of: Tree.name("a", type), usr: "s:s"), "startIndex", "s:s")
            }
            #expect(start("$ss8RepeatedVySSGD") == .count)
            #expect(start("$ss5SliceVySRySiGGD") == .count)
            #expect(start("$ss5SliceVySaySiGGD") == Interval.of(type: Tree.int))
        }

        static func read(_ node: Fleet.Trap.Node, _ facts: inout Facts, _ index: Fleet.Trap.Index = .init()) -> (reading: Reading, value: Interval?) {
            var reading = Self.reading(index)
            let value = reading.value(node, &facts)
            return (reading, value)
        }

        @Test func `where a function ends or an error can leave it, the type's bounds must hold`() {
            let cap = Fleet.Trap.Index.Cap(owner: "s:1t1SV", name: "place", low: "low", high: "high", relation: .most("self.place", "self.row.count"))
            func broken(_ kind: Swift.String) -> Swift.Set<Swift.String> {
                var reading = Self.reading()
                var facts = Facts()
                reading.capped = [cap]
                reading.value(Tree.node(kind, [("sub_expr", Tree.name("a"))]), &facts)
                return reading.broken
            }
            for kind in ["return_stmt", "throw_stmt", "try_expr", "optional_try_expr", "optional_evaluation_expr"] { #expect(broken(kind) == ["place"], "\(kind)") }
            #expect(broken("load_expr").isEmpty)
        }

        @Test func `a number keeps its value through a try, a cast and a place it is written to`() {
            var facts = Facts()
            for kind in ["try_expr", "force_try_expr", "optional_try_expr", "forced_checked_cast_expr", "inout_expr", "load_expr"] {
                #expect(Self.read(Tree.node(kind, Tree.int, [("sub_expr", Tree.number(5))]), &facts).value == .exactly(5), "\(kind)")
            }
            facts.ranges["a"] = .init(2, 300)
            #expect(Self.read(Tree.name("a"), &facts).value == .init(2, 300))
            #expect(Self.read(Tree.name("a", "$ss5UInt8VD"), &facts).value == .init(2, 255))
            #expect(Self.read(Tree.name("b", "$ss5UInt8VD"), &facts).value == .init(0, 255))
        }

        @Test func `a place inside another one is read too`() {
            let place = Tree.node("force_value_expr", Tree.int, [("sub_expr", Tree.name("a", "$sSiSgD"))])
            var facts = Facts()
            #expect(Self.read(Tree.node("throw_stmt", [("sub_expr", place)]), &facts).reading.found.map(\.kind) == [.unwrap])
            #expect(Self.read(Tree.member("n", of: place, usr: "s:1t1SV1nSivp"), &facts).reading.found.map(\.kind) == [.unwrap])
            #expect(Self.read(Tree.node("force_value_expr", Tree.int, [("sub_expr", place)]), &facts).reading.found.map(\.kind) == [.unwrap, .unwrap])
        }

        @Test func `a value that went through a try, an unwrap or a subscript of our own counts as tested`() {
            var index = Fleet.Trap.Index()
            index.declarations["s:1t1SVys"] = .init(usr: "s:1t1SVys", name: "subscript", module: "t", own: true)
            func tested(_ node: Fleet.Trap.Node) -> Swift.Bool? {
                var facts = Self.open("a")
                _ = Self.read(node, &facts, index)
                return facts.limits["a"]?.tested
            }
            for kind in ["try_expr", "optional_try_expr", "force_value_expr"] { #expect(tested(Tree.node(kind, Tree.int, [("sub_expr", Tree.name("a"))])) == true, "\(kind)") }
            #expect(tested(Tree.element(Tree.name("row"), Tree.name("a"), usr: "s:1t1SVys")) == true)
            #expect(tested(Tree.node("optional_evaluation_expr", Tree.int, [("sub_expr", Tree.name("a"))])) == nil)
        }

        @Test func `an element once read is there the next time`() {
            var facts = Facts()
            let element = Tree.element(Tree.name("a", Tree.array), Tree.number(3))
            #expect(Self.read(element, &facts).reading.found.map(\.kind) == [.index])
            #expect(Self.read(element, &facts).reading.found.isEmpty)
        }

        @Test func `an initializer that hands over to another ends with what that one makes`() {
            var facts = Facts()
            #expect(Self.read(Tree.node("rebind_self_in_constructor_expr", [("sub_expr", Tree.number(3))]), &facts).reading.outcomes.map(\.range) == [.exactly(3)])
        }

        @Test func `a function of the module's own that is named and not called is remembered`() {
            var index = Fleet.Trap.Index()
            index.closed["s:1t1fyyF"] = []
            var facts = Facts()
            #expect(Self.read(Tree.name("f", usr: "s:1t1fyyF"), &facts, index).reading.referred == ["s:1t1fyyF"])
            #expect(Self.read(Tree.name("g", usr: "s:1t1gyyF"), &facts, index).reading.referred.isEmpty)
        }

        @Test func `the end of a part may be the end of the whole only where the range leaves it out`() {
            func within(_ sign: Swift.String, _ facts: Facts) -> Swift.Bool {
                let range = Tree.node("prefix_unary_expr", [("fn", Tree.name(sign, "", usr: "s:s")), Tree.list([("", Tree.name("n"))])])
                return Self.reading().within(range, nil, "a", slice: true, facts)
            }
            var facts = Facts()
            facts.set("n", atMost: "a.endIndex")
            #expect(within("..<", facts))
            #expect(!within("...", facts))
            facts.set("n", below: "a.endIndex")
            #expect(within("...", facts))
        }

        @Test func `what a closure must keep is told by what it was lent`() {
            #expect(Fleet.Trap.Lent(kind: .count(of: "a"), writes: 0).reason.contains("count"))
            #expect(Fleet.Trap.Lent(kind: .buffer, writes: 0).reason.contains("buffer"))
        }

        @Test func `a requirement read again for a known type is the caller's own value, and one the caller cannot see is not`() {
            var declaration = Fleet.Trap.Declaration(usr: "s:1t3RowP4sizeSivp", name: "size", module: "t", own: true)
            func key(_ declaration: Fleet.Trap.Declaration, _ usr: Swift.String = "s:1t3RowP4sizeSivp", again: Swift.Bool = true) -> Swift.String? {
                var index = Fleet.Trap.Index()
                index.declarations[declaration.usr] = declaration
                var reading = Self.reading(index)
                reading.again = again
                return reading.source(Tree.member("size", of: Tree.name("a", "$s1t3CupVD"), usr: usr), Self.open("a"))?.key
            }
            #expect(key(declaration) == nil)
            declaration.requirement = true
            #expect(key(declaration) == "a.size")
            #expect(key(declaration, again: false) == nil)
            #expect(key(declaration, "s:Sl5countSivp") == nil)
            declaration.hiddenProtocol = true
            #expect(key(declaration) == nil)
        }

        @Test func `a value made of two of the caller's own is the caller's own, and one made of the same twice is not`() {
            var index = Fleet.Trap.Index()
            index.wrapping = ["s:1t1SVfc"]
            func whole(_ usr: Swift.String, _ second: Swift.String) -> Swift.Set<Swift.String>? {
                Self.reading(index).whole(Tree.call("init", "$s1t1SVD", usr: usr, [("", Tree.name("a")), ("", Tree.name(second))]), Self.open("a", "b"))
            }
            #expect(whole("s:1t1SVfc", "b") == ["a", "b"])
            #expect(whole("s:1t1SVfc", "a") == nil)
            #expect(whole("s:1t1OVfc", "b") == nil)
        }

        @Test func `a name with a known reach is mentioned, unless it can have one value only`() {
            var facts = Facts()
            facts.reaches = ["v": .init(low: 0, high: 9, roots: ["a"]), "w": .init(low: 3, high: 3, roots: [])]
            #expect(Self.reading().mentions(Tree.pair(Tree.name("v"), "+", Tree.name("w")), facts) == ["v"])
            facts.made["x"] = Tree.name("v")
            #expect(Self.reading().mentions(Tree.name("x"), facts) == ["v", "x"])
        }

        @Test func `the most and the least of a type are one value each`() {
            func reach(_ name: Swift.String) -> Fleet.Trap.Reach? {
                Self.reading().reach(Tree.member(name, of: Tree.node("type_expr", "$ss5UInt8VmD"), "$ss5UInt8VD", usr: "s:s5UInt8V"), Facts())
            }
            #expect(reach("max")?.low == 255)
            #expect(reach("max")?.high == 255)
            #expect(reach("min")?.low == 0)
            #expect(reach("min")?.high == 0)
            #expect(reach("zero") == nil)
        }

        @Test func `what a function writes after its end is known from its start`() {
            func deferred(_ kind: Swift.String) -> Swift.Set<Swift.String> {
                var reading = Self.reading()
                let write = Tree.node("assign_expr", [("dest", Tree.name("n")), ("src", Tree.number(1))])
                reading.read(Tree.node("brace_stmt", [("elements", Tree.node(kind, [("body", write)]))]))
                return reading.deferred
            }
            #expect(deferred("defer_stmt") == ["n"])
            #expect(deferred("do_stmt").isEmpty)
        }

        @Test func `an opened value is read as what is done with it, and any other wrapper as what it holds`() {
            func bare(_ kind: Swift.String) -> Swift.String? {
                Reading.bare(Tree.node(kind, [("sub_expr", Tree.name("first")), ("sub_expr", Tree.name("last"))])).reference?.name
            }
            #expect(bare("open_existential_expr") == "last")
            #expect(bare("load_expr") == "first")
        }

        @Test func `a call that hands a number on has the number's name, and a size has the name of its type's parameter`() {
            let reading = Self.reading("s:1t1fyS2iF", .init(parameters: ["n"], key: "n"))
            #expect(reading.key(Tree.call("f", usr: "s:1t1fyS2iF", [("", Tree.name("a"))]), Facts()) == "a")
            #expect(reading.key(Tree.call("f", "$sSSD", usr: "s:1t1fyS2iF", [("", Tree.name("a", "$sSSD"))]), Facts()) == nil)
            let size = Tree.node("type_value_expr", Tree.int, texts: ["param_type": "$sxD"])
            #expect(reading.key(size, Facts()) == "#x.count")
            #expect(reading.key(size, Facts(), plain: true) == nil)
        }

        @Test func `what the base of a subscript changes is changed`() {
            let base = Tree.call("f", Tree.array, usr: "s:1t1fSaySiGyF", [("", Tree.node("inout_expr", [("sub_expr", Tree.name("n"))]))])
            #expect(Self.reading().changed(Tree.element(base, Tree.name("i"))) == ["n"])
        }

        @Test func `the least number divided by minus one has no result, where the caller can give both and the number can be negative`() {
            func roots(_ type: Swift.String) -> Swift.Set<Swift.String>? {
                var facts = Self.open("a", "b")
                facts.set("b", isNot: 0)
                return Self.reading().overflow("/", Tree.name("a", type), Tree.name("b", type), Interval.of(type: type), facts)
            }
            #expect(roots(Tree.int) == ["a", "b"])
            #expect(roots("$sSuD") == nil)
        }

        @Test func `a value differs from a number it cannot be, or was shown not to be`() {
            var facts = Facts()
            facts.ranges["a"] = .init(1, 9)
            facts.set("b", isNot: 0)
            func differs(_ name: Swift.String, _ value: Swift.Int128) -> Swift.Bool { Self.reading().differs(Tree.name(name), from: value, facts) }
            #expect(differs("a", 0))
            #expect(differs("a", 10))
            #expect(!differs("a", 1))
            #expect(!differs("a", 9))
            #expect(differs("b", 0))
            #expect(!differs("b", 1))
        }

        @Test func `the code of one letter is a number, and that of more letters or of another type is none`() {
            func code(_ text: Swift.String, _ type: Swift.String = "$ss5UInt8VD") -> Interval? {
                Reading.literal(Tree.call("init", type, [("ascii", Tree.node("string_literal_expr", "$ss7UnicodeO6ScalarVD", texts: ["value": text]))]))
            }
            #expect(code("a") == .exactly(97))
            #expect(code("é") == nil)
            #expect(code("a", Tree.int) == nil)
        }

        @Test func `a comparison of numbers holds as it is written, and one the tool does not know never does`() {
            func holds(_ left: Swift.Int, _ sign: Swift.String, _ right: Swift.Int) -> Swift.Bool {
                Self.reading().holds(Tree.pair(Tree.number(left), sign, Tree.number(right), "$sSbD"), Facts())
            }
            #expect(![holds(1, "<", 2), holds(1, "<=", 1), holds(2, ">", 1), holds(1, ">=", 1), holds(1, "==", 1), holds(1, "!=", 2)].contains(false))
            #expect(![holds(1, "<", 1), holds(2, "<=", 1), holds(1, ">", 1), holds(1, ">=", 2), holds(1, "==", 2), holds(1, "!=", 1), holds(1, "~=", 1)].contains(true))
        }

        @Test func `a requirement read on a value of a known type is a call of that type's own member`() throws {
            let index = try `Fleet.Trap.Index Tests`.index()
            let size = try #require(index.declarations.values.first { $0.requirement && $0.name == "size" }?.usr)
            func calls(_ type: Swift.String) -> [Swift.String] {
                var reading = Self.reading(index)
                var facts = Facts()
                reading.value(Tree.member("size", of: Tree.name("a", type), usr: size), &facts)
                return reading.calls.flatMap(\.callees)
            }
            #expect(calls("$s1t3CupVD") == index.witnesses(of: size, on: "$s1t3CupVD"))
            #expect(calls("$s1t3CupVD").count == 1)
            #expect(calls("$sxD").isEmpty)
        }
    }
#endif
