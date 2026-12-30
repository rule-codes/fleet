#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Interval Tests` {
        typealias Interval = Fleet.Trap.Interval

        @Test func `a type of the standard library has its own least and most value, and any other type has none`() {
            #expect(Interval.of(type: "$ss5Int16VD") == .init(-32768, 32767))
            #expect(Interval.of(type: "$ss6UInt16VzD") == .init(0, 65535))
            #expect(Interval.of(type: "$s1t1SVD") == nil)
            #expect(Interval.of(type: "Si") == nil)
        }

        @Test func `the opposite of the least value is the most`() {
            #expect(Interval.opposite(3) == -3)
            #expect(Interval.opposite(.min) == .max)
        }

        @Test func `two known numbers are masked, and a range or another sign gives nothing`() {
            let (six, three) = (Interval.exactly(6), Interval.exactly(3))
            #expect(six.masked("&", three) == .exactly(2))
            #expect(six.masked("|", three) == .exactly(7))
            #expect(six.masked("^", three) == .exactly(5))
            #expect(six.masked("+", three) == nil)
            #expect(Interval(0, 6).masked("&", three) == nil)
            #expect(six.masked("&", Interval(0, 3)) == nil)
        }

        @Test func `a range whose ends cross has no width`() {
            #expect(Interval(3, 5).width == 2)
            #expect(Interval(.min, .max).width == .max)
            #expect(Interval(5, 3).width == 0)
        }

        @Test func `an operation gives the least and the most of its ends, and nothing where one does not fit or the divisor can be zero`() {
            let some = Interval(-2, 5)
            #expect(some.applying("+", Interval(1, 3)) == .init(-1, 8))
            #expect(some.applying("-", Interval(1, 3)) == .init(-5, 4))
            #expect(some.applying("*", Interval(-1, 3)) == .init(-6, 15))
            #expect(some.applying("/", Interval(1, 2)) == .init(-2, 5))
            #expect(some.applying("/", Interval(-3, -2)) == .init(-2, 1))
            #expect(some.applying("+", Interval(0, .max)) == nil)
            #expect(some.applying("&", some) == nil)
            for divisor in [Interval(0, 2), Interval(-3, -1), Interval(-1, 4)] {
                #expect(some.applying("/", divisor) == nil)
                #expect(some.applying("%", divisor) == nil)
            }
        }

        @Test func `a remainder lies below the divisor, and is not negative where the number is not`() {
            #expect(Interval(0, 100).applying("%", Interval(1, 8)) == .init(0, 7))
            #expect(Interval(0, 4).applying("%", Interval(1, 8)) == .init(0, 4))
            #expect(Interval(-9, 4).applying("%", Interval(1, 8)) == .init(-7, 7))
            #expect(Interval(-9, 4).applying("%", Interval(-8, -2)) == .init(-7, 7))
        }

        @Test func `a division by all but zero gives no more than the number, and a remainder less than the divisor`() {
            #expect(Interval(3, 9).divided("/", by: Interval(-4, 4)) == .init(-9, 9))
            #expect(Interval(3, 9).divided("/", by: Interval(0, 4)) == .init(0, 9))
            #expect(Interval(-9, 4).divided("/", by: Interval(0, 4)) == .init(-9, 9))
            #expect(Interval(3, 9).divided("%", by: Interval(-4, 2)) == .init(0, 3))
            #expect(Interval(-9, 2).divided("%", by: Interval(-20, 20)) == .init(-9, 9))
            #expect(Interval(-9, -2).divided("%", by: Interval(-4, 4)) == .init(-3, 0))
            #expect(Interval(3, 9).divided("%", by: .exactly(0)) == .init(0, 0))
        }
    }
#endif
