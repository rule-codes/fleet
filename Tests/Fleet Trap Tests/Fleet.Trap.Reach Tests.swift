#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Reach Tests` {
        typealias Reach = Fleet.Trap.Reach
        typealias Interval = Fleet.Trap.Interval

        static func reach(_ low: Swift.Int128?, _ high: Swift.Int128?, _ root: Swift.String = "a") -> Reach { .init(low: low, high: high, roots: [root]) }

        static func ends(_ reach: Reach?) -> [Swift.Int128?]? { reach.map { [$0.low, $0.high] } }

        @Test func `an end outside a type is cut to the type, and one past the other end is lost`() {
            let type = Interval(0, 255)
            #expect(Self.ends(Self.reach(-3, 300).clipped(type)) == [0, 255])
            #expect(Self.ends(Self.reach(3, 30).clipped(type)) == [3, 30])
            #expect(Self.ends(Self.reach(300, 400).clipped(type)) == [nil, 255])
            #expect(Self.ends(Self.reach(-9, -3).clipped(type)) == [0, nil])
            #expect(Self.ends(Self.reach(nil, nil).clipped(type)) == [nil, nil])
        }

        @Test func `a reach covers a type only with both ends, and leaves it with either`() {
            let type = Interval(0, 255)
            #expect(Self.reach(0, 255).covers(type))
            for (low, high) in [(1, 255), (0, 254), (nil, 255), (0, nil)] as [(Swift.Int128?, Swift.Int128?)] { #expect(!Self.reach(low, high).covers(type)) }
            #expect(Self.reach(-1, nil).leaves(type))
            #expect(Self.reach(nil, 256).leaves(type))
            #expect(!Self.reach(0, 255).leaves(type))
            #expect(!Self.reach(nil, nil).leaves(type))
        }

        @Test func `a reach with one end holds that end alone`() {
            #expect([2, 3, 5, 6].map(Self.reach(3, 5).holds) == [false, true, true, false])
            #expect([3, 4].map(Self.reach(3, nil).holds) == [true, false])
            #expect([4, 5].map(Self.reach(nil, 5).holds) == [false, true])
        }

        @Test func `the least value has no opposite`() {
            #expect(Self.ends(Self.reach(-3, 5).negated) == [-5, 3])
            #expect(Self.ends(Self.reach(.min, nil).negated) == [nil, nil])
        }

        @Test func `an operation joins what two reaches come from, and gives nothing where they share it or an end is not known`() {
            let other = Self.reach(2, 4, "b")
            #expect(Self.reach(1, 9).applying("+", other)?.roots == ["a", "b"])
            #expect(Self.ends(Self.reach(1, 9).applying("+", other)) == [3, 13])
            #expect(Self.ends(Self.reach(1, 9).applying("-", other)) == [-3, 7])
            #expect(Self.ends(Self.reach(1, 9).applying("*", other)) == [2, 36])
            #expect(Self.ends(Self.reach(8, 9).applying("/", other)) == [2, 4])
            #expect(Self.ends(Self.reach(nil, .max).applying("+", other)) == [nil, nil])
            #expect(Self.reach(1, 9).applying("+", Self.reach(1, 9)) == nil)
            #expect(Self.reach(1, nil).applying("*", other) == nil)
            #expect(Self.reach(1, 9).applying("&", other) == nil)
        }

        @Test func `a remainder reaches as far as the divisor and the number let it`() {
            let seven = Self.reach(7, 7, "b")
            #expect(Self.reach(0, 90).applying("%", seven)?.roots == ["a"])
            #expect(Self.ends(Self.reach(0, 90).applying("%", seven)) == [0, 6])
            #expect(Self.ends(Self.reach(-90, 90).applying("%", seven)) == [-6, 6])
            #expect(Self.ends(Self.reach(-3, 90).applying("%", seven)) == [nil, 6])
            #expect(Self.reach(0, 5).applying("%", seven) == nil)
            #expect(Self.reach(0, 90).applying("%", Self.reach(6, 7, "b")) == nil)
            #expect(Self.reach(0, 90).applying("%", Self.reach(0, 0, "b")) == nil)
        }
    }
#endif
