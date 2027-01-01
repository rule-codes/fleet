#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Fraction Tests` {
        typealias Fraction = Fleet.Trap.Fraction

        @Test func `arithmetic says where the result may be no number`() {
            let whole = Fraction(0, .infinity)
            #expect(Fraction(1, 2).applying("+", .init(3, 4)) == .init(4, 6))
            #expect(Fraction(1, 2).applying("-", .init(3, 4)) == .init(-3, -1))
            #expect(Fraction(-1, 2).applying("*", .init(3, 4)) == .init(-4, 8))
            #expect(Fraction(1, 2).applying("/", .init(2, 4)) == .init(0.25, 1))
            #expect(whole.applying("-", whole)?.isBlank == true)
            #expect(whole.applying("*", whole)?.isBlank == true)
            #expect(whole.applying("*", .init(1, 2)) == whole)
            #expect(Fraction(1, 2).applying("/", .init(0, 4)) == .any)
            #expect(whole.applying("/", .init(1, .infinity)) == .any)
            #expect(Fraction(1, 2).applying("%", .init(1, 1)) == nil)
        }

        @Test func `the lesser and the greater of two give the first where the second is no number`() {
            let blank = Fraction(0, 9, isBlank: true)
            #expect(Fraction(1, 5).lesser(blank) == .init(0, 5))
            #expect(blank.lesser(.init(1, 5)) == .init(0, 5, isBlank: true))
            #expect(Fraction(1, 5).greater(blank) == .init(1, 9))
            #expect(blank.greater(.init(1, 5)) == .init(1, 9, isBlank: true))
        }

        @Test func `the least of two is the other where one is no number`() {
            let blank = Fraction(0, 9, isBlank: true)
            #expect(Fraction(1, 5).least(.init(2, 3)) == .init(1, 3))
            #expect(Fraction(1, 5).least(blank) == .init(0, 5))
            #expect(blank.least(blank) == blank)
        }

        @Test func `only a number has a whole part`() {
            #expect(Fraction(-1.5, 2.5).truncated == .init(-1, 2))
            #expect(Fraction(0, .infinity).truncated == nil)
            #expect(Fraction(0, 1, isBlank: true).truncated == nil)
        }
    }
#endif
