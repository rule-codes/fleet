#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Reading.isFraction Tests` {
        typealias Main = `Fleet.Trap Tests`

        @Test func `a number held between two bounds converts, and one that may be no number or lies past a bound is a place`() throws {
            let places = try Main.places(
                """
                public func held(_ x: Double) -> Int { Int(max(0, min(255, x))) }
                public func last(_ x: Double) -> Int { Int(min(max(x, 0), 255)) }
                public func wide(_ x: Double) -> Int { Int(min(max(0, x), 0x1p63)) }
                public func open(_ x: Double) -> Int { Int(max(0, x)) }
                public func byte(_ x: Double) -> UInt8 { UInt8(max(0, min(255, x))) }
                public func over(_ x: Double) -> UInt8 { UInt8(max(0, min(256, x))) }
                public func under(_ x: Double) -> UInt8 { UInt8(max(-1, min(255, x))) }
                public func single(_ x: Float) -> Int32 { Int32(max(-32_768, min(32_767, x))) }
                public func least(_ x: Double) -> Int { Int(Double.minimum(Double.maximum(x, 0), 15)) }
                """
            )
            #expect(
                places == [
                    "conversion Int(min(max(x, 0), 255))", "conversion Int(min(max(0, x), 0x1p63))", "conversion Int(max(0, x))", "conversion UInt8(max(0, min(256, x)))",
                    "conversion UInt8(max(-1, min(255, x)))",
                ]
            )
        }

        @Test func `a guard that only a number passes bounds it, and one that no number passes too does not`() throws {
            let places = try Main.places(
                """
                public func between(_ x: Double) -> Int { guard x > 0, x < 1e9 else { return 0 }; return Int(x) }
                public func outside(_ x: Double) -> Int { if x <= 0 || x >= 1e9 { return 0 }; return Int(x) }
                public func number(_ x: Double) -> Int { if x.isNaN || x <= 0 || x >= 1e9 { return 0 }; return Int(x) }
                public func within(_ x: Double) -> Int { guard (0...100).contains(x) else { return 0 }; return Int(x) }
                public func large(_ x: Double) -> Int { guard x.magnitude < 0x1p53 else { return 0 }; return Int(x) }
                public func larger(_ x: Double) -> Int { guard x.magnitude <= 0x1p63 else { return 0 }; return Int(x) }
                public func finite(_ x: Double) -> Int { guard x.isFinite else { return 0 }; return Int(x) }
                public func capped(_ x: Double) -> Int { guard x.isFinite else { return 0 }; return Int(max(min(x, 9), -9)) }
                public func changed(_ x: Double) -> Int { var y = x; guard y > 0, y < 9 else { return 0 }; y *= x; return Int(y) }
                public func written(_ x: Double) -> Int { var y = x; guard y > 0, y < 9 else { return 0 }; y = x; return Int(y) }
                public func chosen(_ x: Double) -> Int { x > 0 && x < 9 ? Int(x) : Int(x) }
                """
            )
            #expect(
                places == [
                    "conversion Int(x)", "conversion Int(x)", "conversion Int(x)", "conversion Int(y)", "conversion Int(y)", "conversion Int(x)",
                ]
            )
        }

        @Test func `a sum that only grows by numbers that are not negative converts below a cap, and one that can fall or be no number is a place`() throws {
            let places = try Main.places(
                """
                public func grown(_ a: [[Int]]) -> Int {
                    var sum = 64.0
                    for one in a { sum += Double(one.count) * size(one) + 10 }
                    return Int(min(sum, 268_435_456))
                }
                public func deep(_ a: [[Int]]) -> Int {
                    var sum = 64.0
                    for one in a { sum += 1; for two in one where two > 0 { sum += Double(one.count) } }
                    return Int(min(sum, 268_435_456))
                }
                public func fallen(_ a: [Int]) -> Int { var sum = 64.0; for one in a { sum += Double(one) }; return Int(min(sum, 9)) }
                public func lessened(_ a: [Int]) -> Int { var sum = 64.0; for one in a { sum -= Double(one.magnitude) }; return Int(min(sum, 9)) }
                public func blank(_ a: [Double]) -> Int { var sum = 64.0; for one in a { sum += one }; return Int(min(sum, 9)) }
                public func uncapped(_ a: [Int]) -> Int { var sum = 64.0; for one in a { sum += Double(one.magnitude) }; return Int(sum) }
                private func size(_ a: [Int]) -> Double { a.isEmpty ? 5 : 7 }
                """
            )
            #expect(places == ["conversion Int(min(sum, 9))", "conversion Int(min(sum, 9))", "conversion Int(min(sum, 9))", "conversion Int(sum)"])
        }

        @Test func `what a number holds past its whole part converts, and what another number holds past it is a place`() throws {
            let places = try Main.places(
                """
                public func rest(_ x: (Double, Int)) -> Int32 {
                    let whole = x.0.rounded(.down)
                    guard let seconds = Int64(exactly: whole) else { return 0 }
                    return Int32(min((x.0 - whole) * 1_000_000_000, 999_999_999)) &+ Int32(truncatingIfNeeded: seconds)
                }
                public func untested(_ x: Double) -> Int32 { let whole = x.rounded(.down); return Int32(min((x - whole) * 9, 9)) }
                public func other(_ x: Double, _ y: Double) -> Int32 {
                    let whole = x.rounded(.down)
                    guard let seconds = Int64(exactly: whole) else { return 0 }
                    return Int32(min((y - whole) * 9, 9)) &+ Int32(truncatingIfNeeded: seconds)
                }
                public func moved(_ x: Double) -> Int32 {
                    var x = x
                    let whole = x.rounded(.down)
                    guard let seconds = Int64(exactly: whole) else { return 0 }
                    x *= 2
                    return Int32(min((x - whole) * 9, 9)) &+ Int32(truncatingIfNeeded: seconds)
                }
                """
            )
            #expect(places == ["conversion Int32(min((x - whole) * 9, 9))", "conversion Int32(min((y - whole) * 9, 9))", "conversion Int32(min((x - whole) * 9, 9))"])
        }

        @Test func `a range up to a number is in order only where that number is known to be one`() throws {
            let places = try Main.places(
                """
                public func above(_ x: Double) -> ClosedRange<Double> { guard x > 0 else { return 0...1 }; return 0...x }
                public func lesser(_ x: Double) -> ClosedRange<Double> { guard x > 0 else { return 0...1 }; return 0...min(x, 1) }
                public func blank(_ x: Double) -> ClosedRange<Double> { if x < 0 { return 0...1 }; return 0...x }
                public func number(_ x: Double) -> ClosedRange<Double> { if x.isNaN || x < 0 { return 0...1 }; return 0...x }
                """
            )
            #expect(places == ["range 0...x"])
            #expect(try Main.own("public func blank(_ x: Double) -> ClosedRange<Double> { if x < 0 { return 0...1 }; return 0...x }").all.count == 1)
        }
    }
#endif
