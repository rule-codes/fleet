#if Command
    import File_System
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Growth Tests` {
        static let source = """
            extension Kit {
                public struct Box: Sendable, Hashable {
                    public init(size: Int) {}
                }

                public struct Shelf: Sendable {
                    public init(_ boxes: [Box]) {}
                    public func count(of word: String) -> Int { 0 }
                    public func tally(_ numbers: Set<Int>) -> Int { 0 }
                    public func index(_ names: [String: Box]) -> Int { 0 }
                    public func unique(_ boxes: Set<Box>) -> Int { 0 }
                    public func bytes(_ data: Set<UInt8>) -> Int { 0 }
                    public func flag(_ on: Bool) -> Int { 0 }
                    public func defaulted(_ words: [String] = []) -> Int { 0 }
                }

                public struct Path: Sendable, ExpressibleByStringLiteral, ExpressibleByArrayLiteral {
                    public init(stringLiteral value: String) {}
                    public init(arrayLiteral elements: Int...) {}
                }
            }
            """

        static var plan: Fleet.Counted.Plan { Fleet.Counted.plan(Fleet.Counted.declarations(in: source)) }

        @Test
        func `a collection or string parameter is sized at n, 2n and 4n elements`() throws {
            let growth = Dictionary(uniqueKeysWithValues: Self.plan.growth.filter { $0.input == nil }.map { ($0.declaration, $0) })
            let n = Fleet.Counted.Growth.size
            let shelf = try #require(growth["Kit.Shelf.init(_:)"])
            #expect(shelf.sizes.map(\.size) == [n, 2 * n, 4 * n])
            #expect(shelf.sizes[0].expression.hasPrefix("Kit.Shelf(Self."))
            let names = Dictionary(uniqueKeysWithValues: Self.plan.values.map { ($0.name, $0.expression) })
            let small = try #require(shelf.sizes[0].uses.compactMap { names[$0] }.first)
            let large = try #require(shelf.sizes[1].uses.compactMap { names[$0] }.first)
            #expect(small.hasSuffix("count: \(n))"))
            #expect(large.hasSuffix("count: \(2 * n))"))
            #expect(small.hasPrefix("Swift.Array(repeating: Self."))
            let word = try #require(growth["Kit.Shelf.count(of:)"])
            let strings = word.sizes.flatMap(\.uses).compactMap { names[$0] }
            #expect(strings.contains("Swift.String(repeating: \"a\", count: \(n))"))
            #expect(strings.contains("Swift.String(repeating: \"a\", count: \(2 * n))"))
            #expect(strings.contains("Swift.String(repeating: \"a\", count: \(4 * n))"))
        }

        @Test
        func `a set and a dictionary key are made from distinct numbers`() throws {
            let growth = Dictionary(uniqueKeysWithValues: Self.plan.growth.filter { $0.input == nil }.map { ($0.declaration, $0) })
            let names = Dictionary(uniqueKeysWithValues: Self.plan.values.map { ($0.name, $0.expression) })
            let tally = try #require(growth["Kit.Shelf.tally(_:)"])
            let set = try #require(tally.sizes[1].uses.compactMap { names[$0] }.last)
            #expect(set == "Swift.Set((0..<\(2 * Fleet.Counted.Growth.size)).map { Swift.Int(truncatingIfNeeded: $0) })")
            let index = try #require(growth["Kit.Shelf.index(_:)"])
            let dictionary = index.sizes[0].uses.compactMap { names[$0] }
            #expect(dictionary.contains { $0.hasPrefix("Swift.Dictionary(uniqueKeysWithValues: (0..<\(Fleet.Counted.Growth.size)).map { (Swift.String($0), Self.") })
        }

        @Test
        func `a call whose parameter has no sized value is listed with its reason`() {
            let unsized = Dictionary(uniqueKeysWithValues: Self.plan.unsized.map { ($0.declaration, $0.reason) })
            #expect(unsized["Kit.Shelf.unique(_:)"]?.contains("distinct elements") == true)
            #expect(unsized["Kit.Shelf.bytes(_:)"]?.contains("distinct elements") == true)
            let measured = Swift.Set(Self.plan.growth.map(\.declaration))
            #expect(!measured.contains("Kit.Shelf.unique(_:)"))
            #expect(!measured.contains("Kit.Shelf.bytes(_:)"))
        }

        @Test
        func `a call with two sized parameters is also sized one at a time`() throws {
            let source = """
                public enum Text {
                    public static func joined(_ parts: [String], separator: String) -> String { "" }
                    public static func count(_ parts: [String]) -> Int { 0 }
                }
                """
            let plan = Fleet.Counted.plan(Fleet.Counted.declarations(in: source))
            let names = Dictionary(uniqueKeysWithValues: plan.values.map { ($0.name, $0.expression) })
            let joined = plan.growth.filter { $0.declaration == "Text.joined(_:separator:)" }
            #expect(joined.map(\.input) == [nil, 0, 1])
            #expect(joined.map(\.inputs) == [2, 2, 2])
            #expect(Set(joined.map(\.test)).count == 3)
            let n = Fleet.Counted.Growth.size
            let large = try joined.map { try #require($0.sizes.last).uses.compactMap { names[$0] }.filter { $0.contains("count: \(4 * n))") }.count }
            #expect(large == [2, 1, 1])
            func isLarge(_ growth: Int, _ use: Int) throws -> Bool {
                names[try #require(joined[growth].sizes.last).uses[use]]?.contains("count: \(4 * n))") == true
            }
            #expect(try [isLarge(1, 0), isLarge(1, 1), isLarge(2, 0), isLarge(2, 1)] == [true, false, false, true])
            #expect(plan.growth.filter { $0.declaration == "Text.count(_:)" }.map(\.input) == [nil])
        }

        @Test
        func `linear in each size but not in both is told apart from quadratic`() throws {
            typealias Grown = Fleet.Counted.Outcome.Grown
            func grown(_ small: Int, _ large: Int) -> Grown {
                .init([.init(size: 1024, calls: 1, bytes: small), .init(size: 2048, calls: 1, bytes: large)])
            }
            let together = grown(1_000_000, 4_000_000)
            let joined = try #require(Grown.judged(together: together, alone: [grown(1_000_000, 2_000_000), grown(1_000_000, 2_000_000)], of: 2))
            #expect(!joined.large.isPastLinear(from: joined.small))
            #expect(joined.product?.large.bytes == 4_000_000)
            let squared = try #require(Grown.judged(together: together, alone: [grown(1_000_000, 4_000_000), grown(1_000_000, 2_000_000)], of: 2))
            #expect(squared.large.isPastLinear(from: squared.small))
            #expect(squared.product == nil)
            let unmeasured = try #require(Grown.judged(together: together, alone: [grown(1_000_000, 2_000_000)], of: 2))
            #expect(unmeasured.large.bytes == 4_000_000)
            #expect(Grown.judged(together: together, alone: [grown(1_000_000, 2_000_000)], of: 1)?.product == nil)
            #expect(Grown.judged(together: .init(), alone: [], of: 1) == nil)
            for alone in [[grown(1_000_000, 1_500_000), grown(1_000_000, 2_000_000)], [grown(1_000_000, 2_000_000), grown(1_000_000, 1_500_000)]] {
                #expect(Grown.judged(together: together, alone: alone, of: 2)?.large.bytes == 2_000_000)
            }
        }

        @Test
        func `a declaration whose call is another's has no growth of its own`() {
            let source = """
                public struct Path: Sendable {
                    public init() {}
                    public func callAsFunction(_ name: String) -> Int { 0 }
                    public func callAsFunction(_ name: String) -> Int { 1 }
                }
                """
            let plan = Fleet.Counted.plan(Fleet.Counted.declarations(in: source))
            #expect(plan.refusals.map(\.reason) == [Fleet.Counted.Refusal.same])
            #expect(plan.growth.map(\.declaration) == ["Path.callAsFunction(_: String)"])
            #expect(plan.unsized.isEmpty)
        }

        @Test
        func `a call with no collection or string parameter has no growth`() {
            let measured = Swift.Set(Self.plan.growth.map(\.declaration))
            let unsized = Swift.Set(Self.plan.unsized.map(\.declaration))
            #expect(!measured.contains("Kit.Shelf.flag(_:)"))
            #expect(!unsized.contains("Kit.Shelf.flag(_:)"))
            #expect(!measured.contains("Kit.Shelf.defaulted(_:)"))
        }

        @Test
        func `a literal initialiser has no growth call, since it may trap on input no literal spells`() {
            let measured = Swift.Set(Self.plan.growth.map(\.declaration))
            let unsized = Swift.Set(Self.plan.unsized.map(\.declaration))
            #expect(!measured.contains("Kit.Path.init(stringLiteral:)"))
            #expect(!measured.contains("Kit.Path.init(arrayLiteral:)"))
            #expect(!unsized.contains("Kit.Path.init(stringLiteral:)"))
        }

        @Test
        func `the suite measures calls and bytes of each call at every size and prints them`() {
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: Self.plan)
            #expect(suite.text.contains("func `Kit.Shelf.init(_:) grows with its input`() {"))
            for size in Fleet.Counted.Growth.sizes {
                #expect(suite.text.contains("Self.grown(\"Kit.Shelf.init(_:) grows with its input\", size: \(size), amounts)"))
            }
            #expect(suite.text.contains("static func grown(_ call: Swift.String, size: Swift.Int, _ amounts: Amounts)"))
            #expect(suite.text.contains("import Counted_Callgrind"))
        }

        @Test
        func `a growth call the compiler refuses is removed with the values it uses`() throws {
            let plan = Self.plan
            let shelf = try #require(plan.growth.first { $0.declaration == "Kit.Shelf.init(_:)" })
            let kept = plan.removing(values: [], calls: [shelf.test])
            #expect(!kept.growth.contains { $0.test == shelf.test })
            #expect(kept.growth.contains { $0.declaration == "Kit.Shelf.count(of:)" })
        }

        @Test
        func `the grown lines of a call are read as its counts at each size`() {
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: Self.plan)
            let output = "grown\tKit.Shelf.init(_:) grows with its input\t1024\t5\t80\tKit\ngrown\tKit.Shelf.init(_:) grows with its input\t2048\t9\t144\tKit\n"
            let outcome = Fleet.Counted.Outcome.run(output, file: File.Path.Component(unchecked: "Kit Allocations Tests.swift"), suite: suite)
            #expect(
                outcome.grown["Kit.Shelf.init(_:) grows with its input"]
                    == .init([.init(size: 1024, calls: 5, bytes: 80), .init(size: 2048, calls: 9, bytes: 144)])
            )
            #expect(outcome.counted.isEmpty)
        }

        @Test
        func `a sized collection of a nested type spells its element as a value of it is spelled`() {
            let source = """
                public struct Box {
                    public struct Edge {
                        public init() {}
                    }
                    public init(edges: [Edge]) {}
                    public init(named: [String: Edge]) {}
                }
                """
            let plan = Fleet.Counted.plan(Fleet.Counted.declarations(in: source), types: Fleet.Counted.types(in: source))
            let types = plan.values.filter { $0.expression.hasPrefix("Swift.") }.map(\.type)
            #expect(Swift.Set(types) == ["Array<Box.Edge>", "Dictionary<String, Box.Edge>"], "\(types)")
        }
    }
#endif
