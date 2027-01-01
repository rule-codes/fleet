#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Reading Tests` {
        typealias Main = `Fleet.Trap Tests`

        @Test func `a crash behind a comparison is a finding where a caller's own values can meet it, and undecided where they cannot be seen to`() throws {
            let split = try Main.split(
                """
                public struct Own { var isEmpty: Bool { false } }
                public final class K {}
                public func own(_ a: Own) { if a.isEmpty { fatalError("own") } }
                public func same(_ a: K, _ b: K) { if a === b { fatalError("same") } }
                public func made(_ a: K) { if a === K() { fatalError("made") } }
                public func chance() { if Bool.random() { fatalError("chance") } }
                public func below(_ a: String, _ b: String) { if a < b { fatalError("below") } }
                public func word(_ a: String) { if a == "x" { fatalError("word") } }
                public func turned(_ a: String) { if "x" == a { fatalError("turned") } }
                public func itself(_ a: Double) { if a < a { fatalError("itself") } }
                public func lowered(_ a: String, _ b: String) { if a.lowercased() == b.lowercased() { fatalError("lowered") } }
                public func rounded(_ a: Double, _ b: Double) { if a.rounded() == b { fatalError("rounded") } }
                public func half(_ a: Double) { if a.rounded() < b(a) { fatalError("half") } }
                func b(_ a: Double) -> Double { a * 2 }
                """
            )
            #expect(
                split.findings == [
                    "fatal fatalError(\"same\")", "fatal fatalError(\"below\")", "fatal fatalError(\"word\")", "fatal fatalError(\"turned\")",
                ]
            )
            #expect(
                split.undecided == [
                    "fatal fatalError(\"own\")", "fatal fatalError(\"made\")", "unseen Bool.random()", "fatal fatalError(\"chance\")",
                    "fatal fatalError(\"itself\")", "fatal fatalError(\"lowered\")", "fatal fatalError(\"rounded\")", "fatal fatalError(\"half\")",
                ]
            )
        }

        @Test func `a crash behind a comparison of numbers is a finding only where the numbers reach it`() throws {
            let split = try Main.split(
                """
                public func equal(_ a: Int, _ b: Int) { if a == b { fatalError("equal") } }
                public func apart(_ a: Int, _ b: Int) { if a != b { fatalError("apart") } }
                public func itself(_ a: Int) { if a != a { fatalError("itself") } }
                public func three(_ a: Int) { if a == 3 { fatalError("three") } }
                public func turned(_ a: Int) { if 3 == a { fatalError("turned") } }
                public func large(_ a: UInt8) { if Int(a) == 300 { fatalError("large") } }
                public func least(_ a: UInt8) { if 300 == Int(a) { fatalError("least") } }
                public func rest(_ a: Int) { if a % 7 == 3 { fatalError("rest") } }
                public func nine(_ a: Int) { if a % 7 == 9 { fatalError("nine") } }
                public func plain(_ a: UInt) { if a % 7 == 6 { fatalError("plain") } }
                public func minus(_ a: UInt) { if Int(a % 7) == -1 { fatalError("minus") } }
                public func small(_ a: Int8) { if a % 7 == -6 { fatalError("small") } }
                public func fixed() { let x = 3; if x != 3 { fatalError("fixed") } }
                public func other() { let x = 3; if x != 4 { fatalError("other") } }
                public func twice(_ a: Int, _ b: Int) { if a &* 2 > b { fatalError("twice") } }
                """
            )
            #expect(
                split.findings == [
                    "fatal fatalError(\"equal\")", "fatal fatalError(\"apart\")", "fatal fatalError(\"three\")", "fatal fatalError(\"turned\")",
                    "fatal fatalError(\"rest\")", "fatal fatalError(\"plain\")", "fatal fatalError(\"small\")", "fatal fatalError(\"other\")",
                ]
            )
            #expect(
                split.undecided == [
                    "fatal fatalError(\"itself\")", "fatal fatalError(\"large\")", "fatal fatalError(\"least\")", "fatal fatalError(\"nine\")",
                    "fatal fatalError(\"minus\")", "fatal fatalError(\"fixed\")", "fatal fatalError(\"twice\")",
                ]
            )
        }

        @Test func `a crash on an empty collection is a finding only where nothing tested or wrote the collection before`() throws {
            let split = try Main.split(
                """
                public struct Pile { var items: [Int] = []
                    public init() {}
                    public mutating func cut() { if items.count > 3 { items.removeLast() }; if items.isEmpty { fatalError("cut") } }
                    public func bare() { if items.isEmpty { fatalError("bare") } }
                    public mutating func cleared() { items = []; if items.isEmpty { fatalError("cleared") } }
                    public func longer() { guard items.count > 2 else { return }; if items.isEmpty { fatalError("longer") } }
                }
                """
            )
            #expect(split.findings == ["fatal fatalError(\"bare\")"])
            #expect(split.undecided == ["fatal fatalError(\"cut\")", "fatal fatalError(\"cleared\")", "fatal fatalError(\"longer\")"])
        }

        @Test func `an index is a finding where a caller's number can pass the end of a collection the caller gave`() throws {
            let split = try Main.split(
                """
                public func upTo(_ c: [Int], _ n: Int) { _ = c[...n] }
                public func from(_ c: [Int], _ n: Int) { _ = c[n...] }
                public func half(_ c: [Int], _ n: Int) { let m = n / 2; _ = c[m] }
                public func byte(_ c: [Int], _ n: UInt8) { _ = c[Int(n)] }
                public func tested(_ c: [Int], _ n: UInt8) { let m = Int(n); if m > 3 { _ = c[m] } }
                public func bounded(_ c: [Int], _ n: UInt8) { let m = Int(n); if m < 30 { _ = c[m] } }
                public func clamped(_ c: [Int], _ n: UInt64) { _ = c[Int(clamping: n)] }
                public func first(_ c: [Int]) { if let _ = c.first { _ = c[0]; _ = c[1] } }
                public func named(_ c: [Int]) { if let x = c.last { _ = c[c.count - 1]; _ = x } }
                public struct Rows { let items: [Int]
                    public init(_ a: [Int]) { items = a }
                    public func at(_ i: Int) { _ = items[i] }
                    public func byte(_ i: UInt8) { _ = items[Int(i)] }
                }
                """
            )
            #expect(split.findings == ["index c[...n]", "index c[n...]", "index c[m]", "index c[Int(n)]", "index items[i]", "index items[Int(i)]"])
            #expect(split.undecided == ["index c[m]", "index c[m]", "index c[Int(clamping: n)]", "index c[0]", "index c[1]"])
        }

        @Test func `a value an optional held is known by what the optional was made from`() throws {
            let split = try Main.split(
                """
                public func inside(_ a: Int?) { if let x = a { if let _ = a { _ = x + 1 } } }
                public func reached(_ a: Int?) { if let _ = a { fatalError() } }
                public func exact(_ a: Int) { if let x = UInt8(exactly: a) { _ = Int(x) + 1; _ = x + 1 } }
                public func wrapped(_ a: Int) { if let x = UInt8(exactly: a &* 2) { _ = Int(x) + 2; _ = x + 2 } }
                public func masked(_ n: Int) { if let x = (n & 3) as Int? { _ = 10 / (x + 1); _ = 10 / x } }
                public func letter(_ a: Character) { if let x = a.asciiValue { _ = x + 128; _ = x + 129 } }
                func three() -> Int? { 3 }
                public func constant() { if let x = three() { _ = 11 / x } }
                func either(_ a: Bool) -> Int? { a ? 3 : 4 }
                public func chosen(_ a: Bool) { if let x = either(a) { _ = 12 / x; _ = 12 / (x - 3) } }
                """
            )
            #expect(split.findings == ["arithmetic x + 1", "fatal fatalError()"])
            #expect(
                split.undecided == [
                    "arithmetic x + 1", "arithmetic x + 2", "arithmetic 10 / x", "arithmetic x + 129", "arithmetic 12 / (x - 3)",
                ]
            )
        }

        @Test func `a place an element was found at is within the collection it was searched in`() throws {
            let split = try Main.split(
                """
                public func array(_ a: [Int]) { if let i = a.firstIndex(of: 1) { _ = a[i]; _ = i + 1; _ = a[i + 1] } }
                public func slice(_ a: [Int], _ s: Int) { if s >= 0, s < a.count, let i = a[s...].firstIndex(of: 1) { _ = a[i]; _ = a[s...i]; _ = i + 2 } }
                public func text(_ a: String) { if let i = a.lastIndex(of: "x") { _ = a[i]; _ = a[..<i]; _ = a[a.index(after: i)...] } }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["index a[i + 1]"])
        }

        @Test func `what a branch wrote or tested holds after it only where that branch goes on`() throws {
            let split = try Main.split(
                """
                public func other(_ a: Bool, _ c: [Int]) -> Int { var n = 0; if a { return 1 } else { n = 2 }; return c[n] }
                public func then(_ a: Bool) -> Int { var n = 0; if a { n = 2 } else { return 1 }; return 10 / n }
                public func above(_ a: Int) -> Int { if a > 0 { print() } else { return 1 }; return 11 / a }
                public func below(_ a: Int) -> Int { if a < 0 { return 1 } else { print() }; return 12 / (a + 1) }
                public func zero(_ a: Int) -> Int { if a < 0 { return 1 } else { print() }; return 13 / a }
                """
            )
            #expect(split.findings == ["arithmetic a + 1"])
            #expect(split.undecided == ["index c[n]", "arithmetic 10 / n", "arithmetic 13 / a"])
        }

        @Test func `a counter keeps its bound where it only moves away from it`() throws {
            let split = try Main.split(
                """
                public func up(_ c: [Int]) { var n = 2; for x in c { if x > 0 { n += 1 } }; _ = 10 / n }
                public func both(_ c: [Int]) { var n = 2; for x in c { if x > 0 { n += 1 } else { n -= 1 } }; _ = 11 / n }
                public func set(_ c: [Int]) { var m = 2; for x in c { if x > 0 { m = x }; m += 1 }; _ = 12 / m }
                public func wide(_ c: [Int]) { var m = 2; for x in c { if x > 0 { m += x } }; _ = 13 / m }
                public func element(_ c: Bool, _ b: inout [Int]) { if c { b[0] += 1 } }
                """
            )
            #expect(split.findings == ["index b[0]"])
            #expect(
                split.undecided == [
                    "arithmetic n += 1", "arithmetic n -= 1", "arithmetic 11 / n", "arithmetic m += 1", "arithmetic 12 / m", "arithmetic m += x",
                    "arithmetic 13 / m", "arithmetic b[0] += 1",
                ]
            )
        }

        @Test func `a loop knows its element by the range, the collection or the condition it runs over`() throws {
            let split = try Main.split(
                """
                public func again(_ c: [Int]) { var n = 0; repeat { n += 1 } while c[n] > 0 }
                public func bytes(_ c: [UInt8]) { for x in c { _ = x + 1 } }
                public func tested(_ c: [Int]) { for x in c where x > 0 { _ = 10 / x }; for x in c where 11 / x > 0 { print() } }
                public func joined(_ a: [Int], _ b: [Int]) { _ = (a + b).map { $0 + 2 } }
                public func mapped(_ a: [Int]) { _ = (0..<a.count).map { a[$0] }; _ = (0...a.count).map { a[ $0] } }
                public func numbered(_ a: [Int]) { for (i, _) in a.enumerated() { _ = a[i] }; for (j, _) in zip(a, a).enumerated() { _ = a[j] } }
                func size() -> Int { 3 }
                public func called(_ a: [Int]) { for i in 0..<size() { _ = a[i] } }
                public func closed(_ c: [Int], _ n: Int) { guard n > 0, n <= c.count else { return }; for i in 0...(n - 1) { _ = c[i] }; for k in 0...n { _ = c[k] } }
                """
            )
            #expect(split.findings == ["arithmetic x + 1", "arithmetic 11 / x"])
            #expect(split.undecided == ["index c[n]", "arithmetic $0 + 2", "index a[ $0]", "index a[j]", "index a[i]", "index c[k]"])
        }

        @Test func `a case is read with the test in its where clause, and that test can crash itself`() throws {
            let split = try Main.split(
                """
                public func literal(_ n: Int) { switch n { case 0: _ = 10 / n; case 1: _ = 11 / n; case 3, 4: _ = 12 / n; default: break } }
                public func tested(_ n: Int) { switch n { case 2 where n < 9: _ = 10 / n; case let x where x > 5: _ = 11 / x; default: _ = 12 / n } }
                public func crashes(_ n: Int) { switch n { case let x where 10 / x > 1: _ = x; default: break } }
                public func either(_ n: Int) { switch n { case let x where x > 5, let x where x < 5: _ = 10 / x; default: break } }
                public func passed(_ n: Int) { switch n { case _ where n < 0: break; case _ where n > 0: _ = 10 / n; default: _ = 11 / n } }
                """
            )
            #expect(split.findings == ["arithmetic 10 / x"])
            #expect(split.undecided == ["arithmetic 10 / n", "arithmetic 12 / n", "arithmetic 10 / x", "arithmetic 11 / n"])
        }

        @Test func `a case holds its subject within its numbers and ranges, and only where every one of them is known`() throws {
            let places = try Main.places(
                """
                public func digit(_ b: UInt8) -> UInt8 { switch b { case 0x30...0x39: b - 0x30; default: 0 } }
                public func some(_ b: UInt8) -> UInt8 { switch b { case 0x30..<0x3A, 0x41: b - 0x30; default: 0 } }
                public func zero(_ b: UInt8) -> UInt8 { switch b { case UInt8(ascii: "0")...UInt8(ascii: "9"): b - UInt8(ascii: "0"); default: 0 } }
                public func one(_ b: UInt8) -> UInt8 { switch b { case 0x30...0x39: b - 0x31; default: 0 } }
                public func low(_ b: UInt8) -> UInt8 { switch b { case 0x30...0x39, 0x10: b - 0x32; default: 0 } }
                public func open(_ b: UInt8, _ c: UInt8) -> UInt8 { switch b { case 0x30...0x39, c: b - 0x33; default: 0 } }
                public func rest(_ b: UInt8) -> UInt8 { switch b { case 0x30...0x39: 0; default: b - 0x34 } }
                """
            )
            #expect(places == ["arithmetic b - 0x31", "arithmetic b - 0x32", "arithmetic b - 0x33", "arithmetic b - 0x34"])
        }

        @Test func `the code of an ASCII character is a number, and a range of two such codes can still be crossed`() throws {
            let places = try Main.places(
                """
                public func a(_ b: UInt8) -> Bool { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(b) }
                public func b(_ b: UInt8) -> Bool { (UInt8(ascii: "9")...UInt8(ascii: "0")).contains(b) }
                public func c(_ b: UInt8) -> UInt8 { b >= UInt8(ascii: "0") ? b - UInt8(ascii: "0") : 0 }
                public func d() -> UInt8 { UInt8(ascii: "\\n") - 10 }
                public func e() -> UInt8 { UInt8(ascii: "\\n") - 11 }
                public func f(_ s: Unicode.Scalar) -> UInt8 { UInt8(ascii: s) }
                """
            )
            #expect(
                places == [
                    #"range UInt8(ascii: "9")...UInt8(ascii: "0")"#, #"arithmetic UInt8(ascii: "\n") - 11"#, "precondition UInt8(ascii: s)",
                ]
            )
        }

        @Test func `a body that is one choice without return gives the values of its branches`() throws {
            let places = try Main.places(
                """
                public enum K { case a, b }
                extension K {
                    var one: Int { switch self { case .a: 1; case .b: 2 } }
                    func two() -> Int { if self == .a { 1 } else { 2 } }
                    func three(_ y: Int) -> Int { switch self { case .a: 1; case .b: if y > 0 { y } else { 3 } } }
                    var four: Int { switch self { case .a: 0; case .b: 2 } }
                    func five(_ y: Int) -> Int { switch self { case .a: 1; case .b: if y > 0 { y } else { 0 } } }
                    func six(_ y: Int) -> Int { let z = if y > 0 { 5 } else { 0 }; return z }
                }
                public func f(_ x: UInt, _ k: K) {
                    _ = x / UInt(k.one)
                    _ = x / UInt(k.two())
                    _ = x / UInt(k.three(4))
                    _ = x / UInt(k.four)
                    _ = 1 / k.five(4)
                    _ = 1 / k.six(4)
                }
                """
            )
            #expect(places == ["arithmetic x / UInt(k.four)", "arithmetic 1 / k.five(4)", "arithmetic 1 / k.six(4)"])
        }

        @Test func `a remainder and a kept count bound an index`() throws {
            let split = try Main.split(
                """
                public func rest(_ a: UInt, _ c: [Int]) { guard !c.isEmpty else { return }; let r = Int(a % UInt(c.count)); _ = c[r] }
                public func bytes(_ a: UInt8, _ b: UInt8) { guard b > 0 else { return }; let r = a % b; _ = b - r; _ = r - b }
                public func count(_ c: [Int]) { let n = c.count; guard n > 0 else { return }; _ = c[n - 1]; _ = c[n] }
                public func less(_ a: UInt, _ b: UInt) { if a > b { _ = a - b }; if a >= b { _ = a - b }; _ = b - a }
                public struct Pair { public let a: UInt; public let b: UInt
                    public init(_ a: UInt, _ b: UInt) { self.a = a; self.b = b }
                    public func apart() { if a >= b { _ = a - b }; _ = b - a }
                }
                """
            )
            #expect(split.findings == ["arithmetic b - a", "arithmetic b - a"])
            #expect(split.undecided == ["index c[r]", "arithmetic r - b", "index c[n]"])
        }

        @Test func `a step, a count and an end of a collection are places where they can be zero, negative or missing`() throws {
            let split = try Main.split(
                """
                public func free(_ n: Int) { for i in stride(from: 0, to: 9, by: n) { _ = i } }
                public func counted(_ a: [Int]) { for i in stride(from: 0, to: 9, by: a.count) { _ = i } }
                public func fixed(_ n: Int) { for i in stride(from: 0, to: 9, by: 2) { _ = i }; for i in stride(from: 9, to: 0, by: -2) { _ = i }; for i in stride(from: 0, to: 9, by: max(1, n)) { _ = i } }
                public func low(_ n: Int) { if n < 5 { for i in stride(from: 1, to: 9, by: n) { _ = i } } }
                public func high(_ n: Int) { if n > 5 { for i in stride(from: 2, to: 9, by: n) { _ = i } } }
                public func wrapped(_ n: Int) { for i in stride(from: 3, to: 9, by: n &+ 1) { _ = i } }
                public func removed(_ a: inout [Int], _ n: Int) { a.removeFirst(n); a.removeLast(2); a.removeLast(); a.removeFirst(0) }
                public func inserted(_ a: inout [Int], _ n: Int) { a.insert(3, at: 0); a.insert(3, at: n) }
                """
            )
            #expect(
                split.findings == [
                    "precondition stride(from: 0, to: 9, by: n)", "precondition stride(from: 0, to: 9, by: a.count)", "index a.insert(3, at: n)",
                ]
            )
            #expect(
                split.undecided == [
                    "precondition stride(from: 1, to: 9, by: n)", "precondition stride(from: 3, to: 9, by: n &+ 1)", "precondition a.removeFirst(n)",
                    "precondition a.removeLast(2)", "precondition a.removeLast()",
                ]
            )
        }

        @Test func `a table of equal keys, a string for a character and memory a closure fills are places`() throws {
            let split = try Main.split(
                """
                public func keys(_ a: [(Int, Int)]) { _ = Dictionary(uniqueKeysWithValues: a) }
                public func mapped(_ a: [Int]) { _ = Dictionary(uniqueKeysWithValues: a.map { ($0, $0) }) }
                public func letter(_ a: String) { _ = Character(a); _ = Character("a"); _ = Unicode.Scalar(a); _ = Character(a + "b") }
                public func filled(_ n: Int) { _ = [Int](unsafeUninitializedCapacity: 3) { _, c in c = 0 } }
                """
            )
            #expect(split.findings == ["precondition Dictionary(uniqueKeysWithValues: a)", "precondition Character(a)"])
            #expect(
                split.undecided == [
                    "precondition Dictionary(uniqueKeysWithValues: a.map { ($0, $0) })", "precondition Character(a + \"b\")",
                    "unseen [Int](unsafeUninitializedCapacity: 3) { _, c in c = 0 }",
                ]
            )
        }

        @Test func `a shift, a mask, a count and a negation keep to the values they can give`() throws {
            let split = try Main.split(
                """
                public func shifted(_ n: UInt8, _ m: Int) { _ = (n >> 3) + 224; _ = (n >> 3) + 225; _ = (m >> 1) + 1; _ = (n >> m) + 1; _ = (n & 7) + 248; _ = (n & 7) + 249 }
                public func counted(_ a: [Int]) { let n = a.count { $0 > 1 }; _ = n + 1; _ = a[n] }
                public func negated(_ a: Int) { _ = +a; _ = -(a & 7); _ = Int8(-(a & 0xFF)); _ = -a }
                """
            )
            #expect(split.findings == ["conversion Int8(-(a & 0xFF))"])
            #expect(
                split.undecided == [
                    "arithmetic (n >> 3) + 225", "arithmetic (m >> 1) + 1", "arithmetic (n >> m) + 1", "arithmetic (n & 7) + 249", "index a[n]",
                    "arithmetic -a",
                ]
            )
        }

        @Test func `a conversion fits where a test or an earlier conversion showed it`() throws {
            let split = try Main.split(
                """
                public func twice(_ a: Int) { _ = Int8(a); _ = Int8(a) }
                public func chain(_ a: Int, _ b: Int) { if a >= 0, a < b, b < 100 { _ = UInt8(a) }; if a >= 0, a < b, b < 300 { _ = UInt8( a) } }
                public func part(_ a: Int) { if a >= -4, a < 100 { _ = UInt8(a) } }
                public func masked(_ a: Int) { let b = a & 0x1FF; _ = UInt8(b); _ = UInt16(b) }
                public func chosen(_ a: Int, _ b: Int) { _ = UInt8(a > b ? a : b); _ = UInt8(a > b ? 3 : 4) }
                public func dropped(_ a: Int?, _ b: Any) { _ = UInt8(a ?? 3); _ = UInt8(b as! Int) }
                public func number(_ d: Double, _ e: Double) { _ = Int(d * 2); _ = Int(2 / d); _ = Int(d * e); _ = Int(d.rounded()); _ = Int(-d); _ = Int(d) }
                """
            )
            #expect(split.findings == ["conversion Int8(a)", "conversion UInt8(b)", "cast b as! Int", "conversion Int(d * 2)"])
            #expect(
                split.undecided == [
                    "conversion UInt8( a)", "conversion UInt8(a)", "conversion UInt8(a > b ? a : b)", "conversion UInt8(a ?? 3)",
                    "conversion UInt8(b as! Int)", "conversion Int(2 / d)", "conversion Int(d * e)", "conversion Int(d.rounded())", "conversion Int(-d)",
                    "conversion Int(d)",
                ]
            )
        }

        @Test func `a generic number is judged by what the caller can hand over`() throws {
            let split = try Main.split(
                """
                public func handed<T: BinaryInteger>(_ a: T, _ b: T) { _ = a / b; _ = a - b }
                public func fixed<T: BinaryInteger>(_ a: T) { _ = a / 2; _ = a + 1; _ = a * 2; _ = 3 / a }
                public func own<T: FixedWidthInteger>(_ a: T) { let b = a &+ 1; _ = b / b; _ = b + 1; _ = T(3) }
                public func narrowed<T: BinaryInteger>(_ a: T) { _ = Int(a); _ = -Int(a) }
                public func whole<T: BinaryFloatingPoint>(_ a: T) { _ = Int(a) }
                public func made<T: SignedInteger>(_ a: T) { _ = T(1.5) }
                """
            )
            #expect(split.findings == ["conversion Int(a)", "conversion Int(a)"])
            #expect(
                split.undecided == [
                    "arithmetic a / 2", "arithmetic a + 1", "arithmetic a * 2", "arithmetic 3 / a", "arithmetic b / b", "arithmetic b + 1",
                    "conversion T(3)", "arithmetic -Int(a)", "conversion Int(a)", "conversion T(1.5)",
                ]
            )
        }

        @Test func `a generic collection is judged by its own ends and by the tests before the read`() throws {
            let split = try Main.split(
                """
                public func ends<C: BidirectionalCollection>(_ c: C) { _ = c[c.startIndex]; _ = c[c.endIndex]; _ = c.index(before: c.startIndex); _ = c.index(after: c.endIndex) }
                public func ranges<C: BidirectionalCollection>(_ c: C, _ i: C.Index, _ j: C.Index) { _ = c[c.startIndex..<c.endIndex]; _ = c[c.startIndex...]; _ = c[...]; _ = c[i..<j]; _ = c[i...] }
                public func tested<C: RandomAccessCollection>(_ c: C, _ i: C.Index, _ j: C.Index) { if i >= c.startIndex, i <= j, j <= c.endIndex { _ = c[i..<j]; _ = c[i...] }; if i >= c.startIndex { _ = c[i...] } }
                public func made<C: RandomAccessCollection>(_ c: C, _ i: (C) -> C.Index, _ j: C.Index) { _ = c[i(c)..<j]; _ = c[j..<i(c)] }
                public func numbered<C: RandomAccessCollection>(_ c: C, _ i: Int) where C.Index == Int { _ = c[i]; _ = c[0]; _ = c[i + 1]; _ = c[Int(clamping: i)] }
                public func given<C: BidirectionalCollection>(_ c: () -> C) { let d = c(); _ = d[d.startIndex]; _ = c()[c().startIndex] }
                """
            )
            #expect(
                split.findings == [
                    "index c[c.startIndex]", "index c.index(before: c.startIndex)", "range i..<j", "index c[i + 1]", "arithmetic i + 1",
                ]
            )
            #expect(
                split.undecided == [
                    "index c[c.endIndex]", "index c.index(after: c.endIndex)", "index c[i..<j]", "index c[i...]", "index c[i...]", "index c[i(c)..<j]",
                    "range i(c)..<j", "index c[j..<i(c)]", "range j..<i(c)", "index c[0]", "index c[Int(clamping: i)]", "index d[d.startIndex]",
                    "index c()[c().startIndex]",
                ]
            )
        }

        @Test func `a wait and the seconds of a duration are judged by the bounds shown`() throws {
            let split = try Main.split(
                """
                public func wait(_ n: UInt64) async throws { try await Task.sleep(nanoseconds: n) }
                public func free(_ a: Duration) { _ = a.components; _ = a.components }
                public func below(_ a: Duration) { if a < .seconds(5) { _ = a.components } }
                public func between(_ a: Duration, _ b: Duration, _ c: Duration) { if a > b, a < c { _ = a.components } }
                public func chain(_ a: Duration, _ b: Duration) { if a >= .zero, a <= b, b <= .seconds(5) { _ = a.components } }
                """
            )
            #expect(split.findings == ["conversion a.components", "conversion a.components"])
            #expect(split.undecided == ["unseen Task.sleep(nanoseconds: n)", "conversion a.components"])
        }

        @Test func `a continuation that is not a local of the function can be resumed twice`() throws {
            let split = try Main.split(
                """
                public func made(_ c: () -> UnsafeContinuation<Void, Never>) { c().resume() }
                public func resume() {}
                public func own() { resume() }
                public struct Holder { var c: UnsafeContinuation<Void, Never>; public func go() { c.resume() } }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["unseen c().resume()", "unseen c.resume()"])
        }

        @Test func `what the tool cannot see in a function that calls itself leaves the crash beside it listed`() throws {
            let split = try Main.split(
                """
                public func again(_ c: [Int], _ n: Int) -> Int { let k = Int.random(in: 0..<3); if n > 0 { _ = again(c, n &- 1) }; return c[k] }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["unseen Int.random(in: 0..<3)", "index c[k]"])
        }

        @Test func `a count a closure leaves is judged by what the closure writes to it`() throws {
            let split = try Main.split(
                """
                public func f(_ s: inout OutputSpan<UInt8>, _ n: Int, _ fill: (UnsafeMutableBufferPointer<UInt8>, inout Int) -> Void) {
                    s.withUnsafeMutableBufferPointer { _, zero in zero = 0 }
                    s.withUnsafeMutableBufferPointer { p, whole in whole = p.count }
                    s.withUnsafeMutableBufferPointer { _, given in given = n }
                    s.withUnsafeMutableBufferPointer { _, wrapped in wrapped = n &+ 1 }
                    s.withUnsafeMutableBufferPointer { _, second in second = 0; second = n }
                    s.withUnsafeMutableBufferPointer { _, raised in raised += 1 }
                    s.withUnsafeMutableBufferPointer { p, once in fill(p, &once) }
                    s.withUnsafeMutableBufferPointer { p, twice in twice = 0; fill(p, &twice) }
                    s.withUnsafeMutableBufferPointer { p, local in var d = 0; fill(p, &d); local = d }
                    s.withUnsafeMutableBufferPointer { p, copied in var d = 0; fill(p, &d); let e = d; copied = e }
                    s.withUnsafeMutableBufferPointer { p, listed in var d = [0]; fill(p, &d[0]); listed = d[0] }
                    s.withUnsafeMutableBufferPointer(fill)
                }
                public func g(_ a: inout [Int], _ body: (inout UnsafeMutableBufferPointer<Int>) -> Void) {
                    a.withContiguousMutableStorageIfAvailable(body)
                    a.withUnsafeMutableBufferPointer { b in _ = b.count }
                    a.withUnsafeMutableBufferPointer { b in b = .init(start: nil, count: 0); b = .init(start: nil, count: 1) }
                }
                """
            )
            #expect(
                split.findings == [
                    "precondition given = n", "precondition fill(p, &once)", "precondition local = d", "precondition copied = e",
                    "precondition s.withUnsafeMutableBufferPointer(fill)", "precondition a.withContiguousMutableStorageIfAvailable(body)",
                ]
            )
            #expect(
                split.undecided == [
                    "precondition wrapped = n &+ 1", "precondition second = n", "precondition raised += 1", "precondition fill(p, &twice)",
                    "precondition listed = d[0]", "unseen a.withContiguousMutableStorageIfAvailable(body)",
                    "precondition b = .init(start: nil, count: 0)", "precondition b = .init(start: nil, count: 1)",
                ]
            )
        }

        @Test func `a bound a type keeps ends with a write of two values at once, of its other half, or through a key path`() throws {
            let split = try Main.split(
                #"""
                public struct Kept { private(set) var items: [Int]; private(set) var head = 0
                    public init(_ a: [Int]) { items = a }
                    public mutating func next() { if head < items.count { _ = items[head]; head += 1 } }
                    public func rest() { _ = items[head...] }
                }
                public struct Paired { private(set) var items: [Int]; private(set) var place = 0; private(set) var other = 0
                    public init(_ a: [Int]) { items = a }
                    public mutating func next() { if place < items.count { place += 1 } }
                    public mutating func jump(_ n: Int) { (place, other) = (n, n) }
                    public func rest() { _ = items[place...]; _ = 10 / (place + 1) }
                }
                public struct Emptied { fileprivate(set) var items: [Int]; private(set) var spot = 0
                    public init(_ a: [Int]) { items = a }
                    public mutating func next() { if spot < items.count { spot += 1 } }
                    public func rest() { _ = items[spot...]; _ = 11 / (spot + 1) }
                }
                public func empty(_ a: inout Emptied) { a.items = [] }
                public struct Pathed { private(set) var items: [Int]; fileprivate(set) var step = 0
                    public init(_ a: [Int]) { items = a }
                    public mutating func next() { if step < items.count { step += 1 } }
                    public func rest() { _ = items[step...]; _ = 12 / (step + 1) }
                }
                public func write(_ a: inout Pathed, _ n: Int) { let path: WritableKeyPath<Pathed, Int> = \.step; a[keyPath: path] = n }
                """#
            )
            #expect(split.findings == [])
            #expect(
                split.undecided == [
                    "index items[head...]", "index items[place...]", "arithmetic 10 / (place + 1)", "arithmetic place + 1", "index items[spot...]",
                    "arithmetic spot + 1", "index items[step...]", "arithmetic 12 / (step + 1)", "arithmetic step + 1",
                ]
            )
        }

        @Test func `a call below is judged by the types and values handed over, and by its default values`() throws {
            let listing = try Main.stacked(
                """
                public protocol Row { func at(_ i: Int) -> Int }
                public struct Cup: Row { public init() {}; public func at(_ i: Int) -> Int { precondition(i % 2 == 0); return i } }
                public struct Bowl: Row { public init() {}; public func at(_ i: Int) -> Int { i } }
                public func run<R: Row>(_ r: R, _ i: Int) { _ = r.at(i) }
                public func over<T: BinaryInteger>(_ a: T, _ b: T) -> UInt8 { UInt8(a / b) }
                public func line(_ a: Int = #line) -> Int { 10 / a }
                public func odd(_ a: Int = 2) { precondition(a % 2 == 1) }
                public func next(_ a: Int = 1) -> Int { a &+ 1 }
                public func typed<T>(_ type: T.Type, _ a: Int = 2) { precondition(a % 2 == 1) }
                public func named<T>(_ type: T.Type, _ a: [Int] = []) -> Int { a[0] }
                public struct Store { public static var all: [Int] = []; public static var first: Int { precondition(all.count > 1); return all[0] } }
                public func swapped<T: BinaryInteger>(_ a: inout T, _ b: T) -> UInt8 { UInt8(b) }
                """,
                """
                public func rows(_ i: Int) { run(Cup(), i); run(Bowl(), i) }
                public func numbers(_ a: Int, _ b: UInt8) { _ = over(a, 3); _ = over(b, 3); _ = over(3, b); _ = over(300 as Int, 1) }
                public func defaults() { _ = line(); odd(); _ = next(); odd(3); typed(Int.self); _ = named(Int.self); _ = Store.first }
                public func changed(_ a: Int, _ b: Int) { var a = a; _ = swapped(&a, 3); _ = swapped(&a, b) }
                """
            )
            #expect(listing.places.map(\.code) == ["run(Cup(), i)", "over(a, 3)", "over(300 as Int, 1)", "odd(3)", "typed(Int.self)", "swapped(&a, b)"])
            #expect(listing.undecided.map(\.code) == ["over(3, b)"])
        }

        @Test func `a generic call below that is handed generic values is undecided where a value was not the caller's own`() throws {
            let listing = try Main.stacked(
                """
                public func plus<T: Numeric>(_ a: T, _ b: T) -> T { a + b }
                public func over<T: BinaryInteger>(_ a: T, _ b: T) -> T { a / b }
                public func at<C: RandomAccessCollection>(_ c: C, _ i: C.Index) -> C.Element { inner(c, i) }
                func inner<C: RandomAccessCollection>(_ c: C, _ i: C.Index) -> C.Element { c[i] }
                """,
                """
                public func numbers<T: BinaryInteger>(_ a: T, _ b: T) { _ = plus(a, b); _ = plus(a, 1); _ = over(a, b); _ = over(2, b) }
                public func places<C: RandomAccessCollection>(_ c: C, _ i: C.Index) { _ = at(c, i); if i < c.endIndex { _ = at(c, c.index(after: i)) } }
                public func fixed(_ c: [Int], _ i: Int) { _ = at(c, i); _ = plus(1, i) }
                """
            )
            #expect(listing.places.map(\.code) == [])
            #expect(listing.undecided.map(\.code) == ["plus(a, 1)", "over(2, b)", "at(c, c.index(after: i))", "plus(1, i)"])
        }

        @Test func `a name taken again is another value, with none of the bounds of the first`() throws {
            let split = try Main.split(
                """
                public func held(_ a: Int?) { let x = 3; _ = 10 / x; if let x = a { _ = 11 / x } }
                public func looped(_ c: [Int]) { let x = 3; _ = 10 / x; for x in c { _ = 12 / x } }
                public func sorted(_ x: Int, _ c: [Int]) { for x in c.sorted() { _ = x + 1 } }
                public func closed(_ x: Int, _ c: [Int]) { _ = c.sorted().map { x in x + 2 } }
                func made(_ a: Int) -> Int { a.nonzeroBitCount &* .max }
                func pair(_ a: Int) -> (Int, Int) { (a &* 3, 1) }
                public func paired(_ x: Int) { do { let (x, _) = pair(x); _ = x + 3 } }
                public func named(_ x: Int) { do { let x = made(x); _ = x + 4 } }
                public func swapped(_ a: Int) { var x = 3; var y = a; _ = 10 / x; swap(&x, &y); _ = 13 / x }
                """
            )
            #expect(split.findings == ["arithmetic 11 / x", "arithmetic 12 / x"])
            #expect(split.undecided == ["arithmetic x + 1", "arithmetic x + 2", "arithmetic x + 3", "arithmetic x + 4", "arithmetic 13 / x"])
        }

        @Test func `what an optional held is there while nothing writes it, and the ends a search found stay in order`() throws {
            let split = try Main.split(
                """
                public func present(_ a: Int?) { if let x = a { _ = a!; _ = x } }
                public func ranged(_ a: String, _ b: String) { if let r = a.firstRange(of: b) { _ = a[..<r.lowerBound]; _ = a[r.upperBound...]; _ = a[r.lowerBound...]; _ = a[r.lowerBound..<r.upperBound]; _ = a[r] } }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["index a[r.lowerBound..<r.upperBound]", "index a[r]"])
        }

        @Test func `a crash behind a test the tool cannot follow is undecided, on either side of the test`() throws {
            let split = try Main.split(
                """
                public func other(_ a: String) { if a.lowercased() == "x" { print() } else { fatalError("other") } }
                public func plain(_ a: Int) { if a == 3 { print() } else { fatalError("plain") } }
                public func flag(_ a: Bool) { if a { fatalError("flag") } }
                public func neither(_ a: Bool) { if !a { fatalError("neither") } }
                public func ternary(_ a: String, _ b: Any) { _ = a.lowercased() == "x" ? (b as! Int) : 1; _ = a.lowercased() == "x" ? 1 : (b as! Int8) }
                public func known(_ a: Bool, _ b: Any) { _ = a ? (b as! Int16) : 1; _ = a ? 1 : (b as! Int32) }
                public func closure(_ c: [Int]) { c.forEach { _ in fatalError("closure") } }
                public func right(_ a: Int?, _ b: Any) { _ = a ?? (b as! Int) }
                public func shown(_ a: String) { precondition(a.lowercased() == "x"); fatalError("shown") }
                """
            )
            #expect(
                split.findings == [
                    "fatal fatalError(\"plain\")", "fatal fatalError(\"flag\")", "fatal fatalError(\"neither\")", "cast b as! Int",
                ]
            )
            #expect(
                split.undecided == [
                    "fatal fatalError(\"other\")", "cast b as! Int", "cast b as! Int8", "cast b as! Int16", "cast b as! Int32",
                    "fatal fatalError(\"closure\")", "precondition precondition(a.lowercased() == \"x\")", "fatal fatalError(\"shown\")",
                ]
            )
        }

        @Test func `two tests joined reach a crash where each can hold beside the other`() throws {
            let split = try Main.split(
                """
                public func both(_ a: Int, _ b: Int) { if a == 3 && b == 4 { fatalError("both") } }
                public func same(_ a: Int) { if a == 3 && a == 4 { fatalError("same") } }
                public func either(_ a: Int, _ b: Int) { if a == 3 || b == 4 { fatalError("either") } }
                public func over(_ a: Int, _ b: Int) { if a.addingReportingOverflow(b).overflow { fatalError("over") } }
                public func within(_ a: Int, _ b: Int) { if !a.addingReportingOverflow(b).overflow { fatalError("within") } }
                public func parted(_ a: Int, _ b: Int) { let (_, o) = a.addingReportingOverflow(b); if o { fatalError("parted") } }
                public func lowered(_ a: String, _ b: String) { if a.lowercased() < b { fatalError("lowered") } }
                public func itself(_ a: String) { if a.lowercased() < a { fatalError("itself") } }
                """
            )
            #expect(
                split.findings == [
                    "fatal fatalError(\"both\")", "fatal fatalError(\"either\")", "fatal fatalError(\"over\")", "fatal fatalError(\"parted\")",
                    "fatal fatalError(\"lowered\")",
                ]
            )
            #expect(split.undecided == ["fatal fatalError(\"same\")", "fatal fatalError(\"within\")", "fatal fatalError(\"itself\")"])
        }

        @Test func `a value a test has read is no longer the caller's own, whatever the test`() throws {
            let split = try Main.split(
                """
                public func evens(_ c: [Int]) { for x in c where x.isMultiple(of: 2) { _ = x + 1 } }
                public func even(_ a: Int, _ b: Int) { if b > 0 && a.isMultiple(of: 2) { _ = a + 2 } }
                public func first(_ a: Int, _ b: Int) { if a.isMultiple(of: 2) && b > 0 { _ = a + 3 } }
                public func ternary(_ a: Int) { _ = a.isMultiple(of: 2) ? a + 4 : 0 }
                public func condition(_ a: Int) { precondition(a.isMultiple(of: 2)); _ = a + 5 }
                public func passed(_ a: Int, _ body: (Int) -> Void) { body(a); _ = a + 6 }
                public func left(_ a: Int, _ b: Int) { if a > 3, b > 0 { return }; _ = a + 7 }
                public func inserted(_ a: inout [Int], _ n: Int) { a.insert(1, at: n); _ = n + 8 }
                public func cut(_ a: [Int], _ n: Int) { _ = a.prefix(n); _ = n + 9 }
                public func divided(_ a: Int, _ n: Int) { _ = a.quotientAndRemainder(dividingBy: n); _ = 10 / n }
                public func moved(_ a: inout [Int], _ n: Int) { a.swapAt(n, 0); _ = n + 10 }
                public func equal(_ a: Int) { if a != 3 { _ = a + 11 }; if a == 3 { print() } else { _ = a + 12 } }
                """
            )
            #expect(
                split.findings == [
                    "precondition precondition(a.isMultiple(of: 2))", "index a.insert(1, at: n)", "precondition a.prefix(n)",
                    "arithmetic a.quotientAndRemainder(dividingBy: n)", "index a.swapAt(n, 0)", "arithmetic a + 11", "arithmetic a + 12",
                ]
            )
            #expect(
                split.undecided == [
                    "arithmetic x + 1", "arithmetic a + 2", "arithmetic a + 3", "arithmetic a + 4", "arithmetic a + 5", "arithmetic a + 6",
                    "arithmetic a + 7", "arithmetic n + 8", "arithmetic n + 9", "arithmetic 10 / n", "arithmetic n + 10",
                ]
            )
        }

        @Test func `a crash in a part of a statement is seen in every part`() throws {
            let split = try Main.split(
                """
                public func subject(_ a: Int?) { switch a! { case 1: print(); default: break } }
                public func tested(_ a: Int?) { _ = a! > 0 ? 1 : 2 }
                public func joined(_ a: Int?, _ b: Int?) { _ = a! > 0 && b! > 0 }
                public func target(_ a: inout [Int], _ i: Int) { a[i] = 3 }
                public func resumed(_ a: Int?) async -> Int { await withUnsafeContinuation { c in c.resume(returning: a!) } }
                public struct Steps: Sequence, IteratorProtocol { var left: Int; public init(_ n: Int) { left = n }
                    public mutating func next() -> Int? { left -= 1; precondition(left != 7); return left > 0 ? left : nil } }
                public func stepped(_ s: Steps) { for _ in s { print() } }
                """
            )
            #expect(
                split.findings == [
                    "unwrap a!", "unwrap a!", "unwrap a!", "unwrap b!", "index a[i]", "unwrap a!", "arithmetic left -= 1", "call s",
                ]
            )
            #expect(split.undecided == ["precondition precondition(left != 7)"])
        }

        @Test func `the right side of a test knows what the left side showed`() throws {
            let split = try Main.split(
                """
                public func zero(_ a: Int) { _ = a <= 0 || 10 / a > 1; _ = a > 0 && 11 / a > 1; _ = a <= 0 && 12 / a > 1; _ = a > 0 || 13 / a > 1 }
                public func least(_ a: Int) { _ = min(a, 3) + 1; _ = max(a, 0) - 1; _ = min(a, 3) - 1; _ = abs(a & 7) + 1; _ = -(a & 7) - 1 }
                public func kept(_ a: Int) { if a >= -4, a < 100 { let b = UInt8(a); _ = b + 156; _ = b + 157 } }
                public func wide(_ a: [Int]) { _ = Int32(a.count); _ = Int64(a.count) }
                """
            )
            #expect(split.findings == ["conversion Int32(a.count)"])
            #expect(
                split.undecided == [
                    "arithmetic 12 / a", "arithmetic 13 / a", "arithmetic min(a, 3) - 1", "conversion UInt8(a)", "arithmetic b + 157",
                ]
            )
        }

        @Test func `a range gives its element an end the loop can rest on`() throws {
            let split = try Main.split(
                """
                public func steps() { for i in 0..<10 { _ = UInt8(i * 28) }; for i in 0...10 { _ = UInt8(i * 28 + 1) } }
                public func closed(_ c: [Int], _ n: Int) { guard n >= 0, n < c.count else { return }; for i in 0...n { _ = c[i] } }
                public func indices(_ c: [Int]) { for i in c.indices { _ = c[0]; _ = c[i]; _ = c[1] } }
                public func copied(_ c: [Int], _ i: Int) { let j = i; if i >= 0, i < c.count { _ = c[j] } }
                public func lowered(_ c: [Int], _ i: Int) { if i < c.count, i > 0 { var j = i; j -= 1; _ = c[j]; j -= 1; _ = c[j] } }
                """
            )
            #expect(split.findings == ["index c[1]"])
            #expect(split.undecided == ["conversion UInt8(i * 28 + 1)", "index c[j]", "index c[j]"])
        }

        @Test func `a counter that is also set by another value has no bound`() throws {
            let split = try Main.split(
                """
                public func mixed(_ c: [Int]) { var m = 2; for x in c { if x > 0 { m += x } else { m += 1 } }; _ = 10 / m }
                public func far(_ c: [Int]) { var m = 2; for _ in c { m += 65537 }; _ = 11 / m }
                public func leaving(_ n: Int, _ b: Bool) { if n <= 0 { if b { return } else { return } }; _ = 12 / n }
                public func staying(_ n: Int, _ b: Bool) { if n <= 0 { if b { return } else { print() } }; _ = 13 / n }
                """
            )
            #expect(split.findings == ["arithmetic 13 / n"])
            #expect(split.undecided == ["arithmetic m += x", "arithmetic m += 1", "arithmetic 10 / m", "arithmetic m += 65537", "arithmetic 11 / m"])
        }

        @Test func `a bound a type keeps ends where its value is handed over to be written`() throws {
            let split = try Main.split(
                """
                public struct Lent { private(set) var items: [Int]; private(set) var head = 0
                    public init(_ a: [Int]) { items = a }
                    public mutating func next() { if head < items.count { head += 1 } }
                    public mutating func lend() { lower(&head) }
                    public func rest() { _ = 10 / (head + 1) }
                }
                func lower(_ a: inout Int) { a &-= 1 }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["arithmetic 10 / (head + 1)", "arithmetic head + 1"])
        }

        @Test func `a call is safe where the caller keeps what the callee asks, in whatever way the callee asks it`() throws {
            let listing = try Main.stacked(
                """
                public func least(_ a: Int) { if a < 0 { fatalError() } }
                public func guarded(_ a: Int) { guard a > 0 else { fatalError() } }
                public func exact(_ a: Int) { guard let b = UInt8(exactly: a) else { fatalError() }; print(b) }
                public func above(_ a: Int) { guard let b = UInt8(exactly: a), b > 3 else { fatalError() } }
                public func two(_ a: Int, _ b: Int) { guard a > 0, b > 0 else { fatalError() } }
                public func up(_ a: Int) -> Int { a + 1 }
                public func down(_ a: Int) -> Int { a - 1 }
                public func lift(_ a: Int) -> Int { a + 3 }
                public func drop(_ a: Int) -> Int { a - 3 }
                """,
                """
                public func f() {
                    least(3); least(-1); guarded(1); guarded(0); exact(255); exact(256); above(4); above(3); above(300)
                    two(1, 1); two(0, 1); two(1, 0); _ = up(3); _ = up(.max); _ = down(3); _ = down(.min)
                    _ = lift(.max - 3); _ = lift(.max - 2); _ = drop(.min + 3); _ = drop(.min + 2)
                }
                public func g(_ a: Int) { least(a); if a >= 0 { least( a) }; if a > 0 { guarded(a); _ = down(a) } }
                """
            )
            #expect(
                listing.places.map(\.code) == [
                    "least(-1)", "guarded(0)", "exact(256)", "above(300)", "two(0, 1)", "two(1, 0)", "up(.max)", "down(.min)", "lift(.max - 2)",
                    "drop(.min + 2)", "least(a)",
                ]
            )
            #expect(listing.undecided.map(\.code) == ["above(3)"])
        }

        @Test func `a value an optional is bound to keeps the bounds of the first until it is written`() throws {
            let split = try Main.split(
                """
                public func bound(_ c: [Int], _ i: Int) { if i >= 0, i < c.count { if var x = i as Int? { _ = c[x]; x = 9; _ = c[ x] } } }
                func made(_ a: Int) -> Int? { a }
                public func above(_ a: Int) { if let x = made(a) { if x > 3 { _ = x + 5 }; if x < 3 { _ = x + 6 } } }
                public func below(_ b: Box) { if b.count > 3 { _ = b.count + 7 }; if b.count < 3 { _ = b.count + 8 } }
                public struct Box { public var count: Int; public init(_ n: Int) { count = n } }
                """
            )
            #expect(split.findings == ["arithmetic x + 5", "arithmetic b.count + 7"])
            #expect(split.undecided == ["index c[ x]"])
        }

        @Test func `an index a loop sets from another index is within the collection only where every one of them is`() throws {
            let split = try Main.split(
                """
                public func kept(_ c: String, _ k: String.Index) { var i = c.startIndex; var j = c.startIndex; while k != c.startIndex { _ = c[i...]; i = j; j = c.endIndex } }
                public func chained(_ c: String, _ k: String.Index) { var i = c.startIndex; var j = c.startIndex; while k != c.startIndex { _ = c[ i...]; i = j; j = k } }
                public func replaced<C: Collection>(_ a: C, _ b: C) { var c = a; var i = c.startIndex; while i < c.endIndex { _ = c[i]; i = c.index(after: i); c = b } }
                public func assigned<C: Collection>(_ c: C, _ k: C.Index) { var i = c.endIndex; if k >= c.startIndex { i = k; if i < c.endIndex { _ = c[i ] } } }
                public func untested<C: Collection>(_ c: C, _ k: C.Index) { var i = c.endIndex; i = k; if i < c.endIndex { _ = c[ i] } }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["index c[ i...]", "index c[i]", "index c[ i]"])
        }

        @Test func `an index that only moves forward stays behind the start of its collection`() throws {
            let split = try Main.split(
                """
                public func skip<C: Collection>(_ c: C) { var a = c.startIndex; while a < c.endIndex { _ = c[a]; c.formIndex(after: &a); c.formIndex(after: &a) } }
                public func mixed<C: Collection>(_ c: C) { var b = c.startIndex; while b < c.endIndex { _ = c[b]; b = c.index(after: b); c.formIndex(after: &b) } }
                public func beside<C: Collection>(_ c: C, _ move: (inout C.Index) -> Void) { var h = c.startIndex; var k = c.startIndex; while h < c.endIndex { _ = c[h]; c.formIndex(after: &h); c.formIndex(after: &h); move(&k) } }
                public func back<C: BidirectionalCollection>(_ c: C) { var d = c.startIndex; while d < c.endIndex { _ = c[d]; c.formIndex(before: &d) } }
                public func set<C: Collection>(_ c: C, _ i: C.Index) { var e = c.startIndex; while e < c.endIndex { _ = c[e]; c.formIndex(after: &e); c.formIndex(after: &e); e = i } }
                public func handed<C: Collection>(_ c: C, _ move: (inout C.Index) -> Void) { var g = c.startIndex; while g < c.endIndex { _ = c[g]; c.formIndex(after: &g); c.formIndex(after: &g); move(&g) } }
                public func other<C: Collection>(_ c: C, _ i: C.Index) { var n = c.startIndex; while n < c.endIndex { _ = c[n]; c.formIndex(after: &n); c.formIndex(after: &n); n = c.index(after: i) } }
                public func once<C: Collection>(_ c: C) { var i = c.startIndex; if i < c.endIndex { c.formIndex(after: &i); _ = c[i]; if i < c.endIndex { _ = c[ i] } } }
                """
            )
            #expect(split.findings == [])
            #expect(
                split.undecided == [
                    "index c.formIndex(after: &a)", "index c.formIndex(after: &b)", "index c.formIndex(after: &h)", "index c[d]", "index c.formIndex(before: &d)", "index c[e]",
                    "index c.formIndex(after: &e)", "index c[g]", "index c.formIndex(after: &g)", "index c[n]", "index c.formIndex(after: &n)", "index c[i]",
                ]
            )
        }

        @Test func `the name of an element has none of the bounds of a value outside the loop or the closure`() throws {
            let split = try Main.split(
                """
                public func ranged(_ c: [Int], _ i: Int, _ n: UInt8) { if i < c.count { for i in 0..<Int(n) { _ = c[i] } } }
                public func numbered(_ c: [Int], _ d: [Int], _ i: Int) { if i < c.count { for (i, _) in d.enumerated() { _ = c[ i] } } }
                public func mapped(_ c: [Int], _ i: Int, _ n: UInt8) { if i < c.count { _ = (0..<Int(n)).map { i in c[i ] } } }
                public func filled<let n: Int>(_ a: InlineArray<n, Int>, _ c: [Int], _ i: Int) -> InlineArray<n, Int> { if i < c.count { return InlineArray { i in c[ i ] } }; return InlineArray { i in a[i] } }
                public func held(_ o: Int?, _ x: Int) { if x > 0 { _ = o.map { x in 10 / x }; _ = 11 / x } }
                public func ends(_ c: [Int]) { for i in c.indices { precondition(i < c.count) }; for j in c.indices { precondition(j < c.endIndex) } }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["index c[i]", "index c[ i]", "index c[i ]", "index c[ i ]", "arithmetic 10 / x"])
        }

        @Test func `two tests joined limit a value where both hold, and leave nothing known where one of them may not`() throws {
            let split = try Main.split(
                """
                public func joined(_ a: Int, _ b: Int) { if b > 0 && a > 3 { _ = a + 1 } }
                public func neither(_ a: Int, _ b: Int) { if !(a < 3 || b > 0) { _ = a + 2 } }
                public func either(_ a: Int, _ b: Int) { if a > 3 || b > 0 { _ = a + 3 } }
                public func apart(_ a: Int, _ b: Int) { if !(a > 3 && b > 0) { _ = a + 4 } }
                public func right(_ a: Int) { _ = a.isMultiple(of: 2) && a + 5 > 3; _ = a > 3 && a + 6 > 3; _ = a > 3 || a + 7 > 3 }
                public func labels(_ n: Int, _ m: Int) { switch n { case _ where n > 0, _ where m > 0: _ = 10 / n; default: break } }
                """
            )
            #expect(split.findings == ["arithmetic a + 1", "arithmetic a + 2", "arithmetic a + 6"])
            #expect(split.undecided == ["arithmetic a + 3", "arithmetic a + 4", "arithmetic a + 5", "arithmetic 10 / n"])
        }

        @Test func `a value made from a bounded one has the bounds the step leaves it`() throws {
            let split = try Main.split(
                """
                public func converted(_ a: UInt, _ b: UInt) { if a <= b { let d = UInt(a); _ = b - d; _ = d - b } }
                public func negated(_ a: Int) { _ = Int8(-(a & 7)); let n = -(a & 7); _ = Int8(n) }
                public func added(_ n: UInt8) { let s = n + 200; _ = s - 200; _ = s - 201 }
                public func counted() { var n = 3; n += 4; _ = UInt8(n); n *= 2; _ = 10 / n; n -= 14; _ = 11 / n }
                """
            )
            #expect(split.findings == ["arithmetic d - b", "arithmetic n + 200"])
            #expect(split.undecided == ["arithmetic s - 201", "arithmetic 11 / n"])
        }

        @Test func `the time between two moments of any clock may not fit, and between two of the system's clocks it does`() throws {
            let split = try Main.split(
                """
                public func any<C: Clock>(_ c: C) -> Int64 where C.Duration == Duration { c.now.duration(to: c.now).components.seconds }
                public func own(_ c: ContinuousClock) -> Int64 { c.now.duration(to: c.now).components.seconds }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["conversion c.now.duration(to: c.now).components"])
        }

        @Test func `a private function knows what its callers tested of its arguments and of its type`() throws {
            let split = try Main.split(
                """
                public struct Grid { public let items: [Int]; public let at: Int
                    public init(_ a: [Int], _ n: Int) { items = a; at = n }
                    public func below() { if at >= 0, at < items.count { one() } }
                    public func most() { if at >= 0, at <= items.count { two() } }
                    public func small() { if at >= 0, at < 100 { three() } }
                    public func open() { four() }
                    private func one() { _ = items[at] }
                    private func two() { _ = items[..<at]; _ = items[ at] }
                    private func three() { _ = UInt8(at); _ = Int8(at + 28) }
                    private func four() { _ = items[ at ] }
                }
                public func below(_ c: [Int], _ n: Int) { if n >= 0, n < c.count { one(c, n) } }
                public func most(_ c: [Int], _ n: Int) { if n >= 0, n <= c.count { two(c, n) } }
                private func one(_ d: [Int], _ m: Int) { _ = d[m] }
                private func two(_ d: [Int], _ m: Int) { _ = d[..<m]; _ = d[ m] }
                """
            )
            #expect(split.findings == ["index items[ at ]"])
            #expect(split.undecided == ["index items[ at]", "index d[ m]"])
        }

        @Test func `a bound a type keeps ends only for the value that is written from outside, by a step or through a key path`() throws {
            let split = try Main.split(
                #"""
                public struct Kept { private(set) var items: [Int]; fileprivate(set) var head = 0; private(set) var spot = 0; var note = 0
                    public init(_ a: [Int]) { items = a }
                    public init(one n: Int) { self.init([n]) }
                    public init(copy o: Kept) { self = o }
                    public mutating func next() { guard spot < items.count else { return }; spot += 1; note = 3 }
                    public func rest() { _ = items[head...]; _ = items[spot...] }
                }
                public func mark(_ a: inout Kept) { a.note = 3 }
                public func raise(_ a: inout Kept) { a.head += 1 }
                public struct Pathed { private(set) var items: [Int]; fileprivate(set) var step = 0; private(set) var place = 0
                    public init(_ a: [Int]) { items = a }
                    public func rest() { _ = items[step...]; _ = items[place...] }
                }
                public func write(_ a: inout Pathed, _ n: Int) { let path: WritableKeyPath<Pathed, Int> = \.step; a[keyPath: path] = n }
                public struct Lent { private(set) var items: [Int]; private(set) var end = 0; private(set) var sum = 0
                    public init(_ a: [Int]) { items = a }
                    public mutating func add() { sum += raised(&end) }
                    public func rest() { _ = items[end...] }
                }
                func raised(_ a: inout Int) -> Int { a = 9; return 1 }
                """#
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["index items[head...]", "index items[step...]", "arithmetic sum += raised(&end)", "index items[end...]"])
        }

        @Test func `a bound a type keeps is true of each value its initializers make`() throws {
            let split = try Main.split(
                """
                public struct Open { private(set) var items: [Int] = []; private(set) var head = 3
                    public init() {}
                    public func rest() { _ = items[head...] }
                }
                public struct Kept { private(set) var items: [Int]; private(set) var place = 0
                    public init(_ a: [Int]) { items = a }
                    public func rest() { _ = items[place...] }
                }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["index items[head...]"])
            let late = """
                public struct Late { private(set) var items: [Int]; private(set) var end = 0
                    public init(_ a: [Int]) { items = a }
                    public init(one n: Int) { self.init([n]); end = 2 }
                    public func rest() { _ = items[end...] }
                }
                """
            #expect(try Main.split(late).undecided == ["index items[end...]"])
        }

        @Test func `a call below is judged by both ends of what it converts`() throws {
            let split = try Main.across(
                "public func octet(_ a: Int) -> UInt8 { UInt8(a) }",
                """
                public func f() { _ = octet(-1); _ = octet(0); _ = octet(255); _ = octet(256) }
                public func low(_ a: Int) { if a >= 0 { _ = octet(a) } }
                public func high(_ a: Int) { if a < 256 { _ = octet( a) } }
                public func both(_ a: Int) { if a >= 0, a < 256 { _ = octet(a ) } }
                """
            )
            #expect(split.findings == ["octet(-1)", "octet(256)"])
            #expect(split.undecided == ["octet(a)", "octet( a)"])
        }

        @Test func `a closure handed to the library is told what the library checks, and one handed to a function of our own is not`() throws {
            let listing = Fleet.Trap.Listing.of([
                try Main.module(
                    """
                    public struct Own { public init() {}; public func withContiguousMutableStorageIfAvailable(_ body: (inout Int) -> Void) {} }
                    public func own(_ o: Own, _ n: Int) { o.withContiguousMutableStorageIfAvailable { b in b = n } }
                    public func kept(_ a: inout [Int], _ body: (inout UnsafeMutableBufferPointer<Int>) -> Void) { a.withUnsafeMutableBufferPointer(body) }
                    public func counted(_ s: inout OutputSpan<UInt8>, _ fill: (UnsafeMutableBufferPointer<UInt8>, inout Int) -> Void) { s.withUnsafeMutableBufferPointer(fill) }
                    """
                )
            ])
            #expect(
                listing.all.map { [$0.code, $0.reason] } == [
                    ["a.withUnsafeMutableBufferPointer(body)", "the library checks that the closure keeps the buffer"],
                    ["s.withUnsafeMutableBufferPointer(fill)", "the library checks the count the closure leaves"],
                ]
            )
        }

        @Test func `a value a case binds is limited by its test, and by none of two`() throws {
            let split = try Main.split(
                """
                public func one(_ n: Int) { switch n { case let x where x > 3: _ = x + 1; default: break } }
                public func two(_ n: Int) { switch n { case let x where x > 3, let x where x < -3: _ = x + 2; default: break } }
                """
            )
            #expect(split.findings == ["arithmetic x + 1"])
            #expect(split.undecided == ["arithmetic x + 2"])
        }

        @Test func `a step along a collection is followed to its end and to its start, and no further`() throws {
            let split = try Main.split(
                """
                public func forward<C: Collection>(_ c: C) { var i = c.startIndex; if i < c.endIndex { c.formIndex(after: &i); _ = c[i...]; _ = c[..<i]; _ = c[i] } }
                public func back<C: BidirectionalCollection>(_ c: C) { var i = c.endIndex; if c.startIndex < i { c.formIndex(before: &i); _ = c[ i]; c.formIndex(before: &i) } }
                public func slices<C: Collection>(_ c: C, _ i: C.Index, _ j: C.Index) { if i >= c.startIndex, i <= c.endIndex { _ = c[i...]; _ = c[..<i]; _ = c[...i]; if i <= j { _ = c[i..<j] } } }
                public func made<C: RandomAccessCollection>(_ made: () -> C, _ i: C.Index) { let d = made(); _ = d[i] }
                public func cut(_ a: inout [Int]) { if a.count > 3 { a.swapAt(0, 1) } }
                public func sliced(_ a: inout ArraySlice<Int>) { if a.count > 3 { a.swapAt(1, 2) } }
                public func part(_ a: inout [Int]) { if a.count > 3 { a[2...].swapAt(1, 3) } }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["index c[i]", "index c.formIndex(before: &i)", "index c[...i]", "index c[i..<j]", "index d[i]", "index a.swapAt(1, 2)", "index a[2...].swapAt(1, 3)"])
        }

        @Test func `a count of the type's own moves with its bound, and one without a sign cannot fall`() throws {
            let split = try Main.split(
                """
                public struct Tally { private var n: UInt = 0; public init() {}
                    public mutating func up() { n += 1 }
                    public mutating func down() { n -= 1 }
                }
                public struct Row { public let items: [Int]; private var n = 0; public init(_ a: [Int]) { items = a }
                    public mutating func next() { if n < items.count { _ = items[n]; n += 1; _ = items[ n] } }
                }
                public func left(_ s: inout OutputSpan<UInt8>) { s.withUnsafeMutableBufferPointer { p, n in let m = n; n = 0; n = m } }
                public func half(_ a: Int) { if a > -5, a < 10 { _ = UInt8(a * 2) + 237; _ = UInt8( a * 2) + 238 } }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["arithmetic n -= 1", "index items[ n]", "conversion UInt8(a * 2)", "arithmetic UInt8( a * 2) + 238", "conversion UInt8( a * 2)"])
        }

        @Test func `a step of one is safe below a bound, whatever type steps, and only once`() throws {
            let split = try Main.split(
                """
                extension BinaryInteger { public static var one: Self { 1 }; public static var two: Self { 2 } }
                public func added<T: BinaryInteger>(_ a: T) { _ = a + .one; _ = a + .two }
                public struct Slot { var raw: Int; public static func < (l: Slot, r: Slot) -> Bool { l.raw < r.raw }; public static var one: Slot { Slot(raw: 1) }
                    public static func + (l: Slot, r: Slot) -> Slot { precondition(l.raw < 9); return l }
                    public static func += (l: inout Slot, r: Slot) { precondition(l.raw < 9 ); l.raw &+= r.raw }
                }
                public func plus(_ s: Slot, _ end: Slot) { if s < end { _ = s + .one }; _ = s  + .one }
                public func twice(_ s: Slot, _ end: Slot) { var t = s; if t < end { t += .one; t  += .one } }
                """
            )
            #expect(split.findings == ["arithmetic a + .one"])
            #expect(split.undecided == ["arithmetic a + .two", "precondition precondition(l.raw < 9)", "precondition precondition(l.raw < 9 )", "call s  + .one", "call t  += .one"])
        }

        @Test func `a call below is judged by what the caller tested of all it hands over`() throws {
            let split = try Main.across(
                """
                public func up(_ a: Int) -> Int { a + 3 }
                public func made(_ a: Int) -> UInt8 { UInt8(a &* 2) }
                public func both(_ c: [Int], _ i: Int, _ k: Int) -> UInt8 { _ = c[i]; return UInt8(k * 2) }
                public protocol Row { func at(_ i: Int) -> Int }
                public struct Cup: Row { public init() {}; public func at(_ i: Int) -> Int { precondition(i % 2 == 0); return i } }
                public struct Bowl: Row { public init() {}; public func at(_ i: Int) -> Int { i } }
                extension Row { public func twice(_ i: Int) -> Int { at(i) } }
                """,
                """
                public func chain(_ a: Int, _ b: Int) { if a < b, b < 100 { _ = up(a) }; if a < b, b <= .max - 2 { _ = up( a) } }
                public func doubled() { _ = made(300) }
                public func placed(_ c: [Int], _ i: Int) { if i >= 0, i < c.count { _ = both(c, i, 3) }; _ = both( c, i, 3) }
                public func rows(_ i: Int) { _ = Cup().twice(i); _ = Bowl().twice(i) }
                """
            )
            #expect(split.findings == ["both( c, i, 3)", "Cup().twice(i)"])
            #expect(split.undecided == ["up( a)", "made(300)"])
        }

        @Test func `a number with a fraction can always be negated, and a whole one cannot`() throws {
            let split = try Main.across(
                """
                public func turned<T: SignedNumeric>(_ a: inout T) { a.negate() }
                """,
                """
                public func generic<T: BinaryFloatingPoint>(_ a: inout T) { turned(&a) }
                public func double(_ d: inout Double) { turned(&d); d.negate() }
                public func whole(_ i: inout Int) { turned(&i); i.negate() }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["turned(&i)", "i.negate()"])
        }

        @Test func `a count says what is wrong with it, and is no longer the caller's own after it`() throws {
            let listing = Fleet.Trap.Listing.of([
                try Main.module(
                    """
                    public func f(_ n: Int) { _ = repeatElement({ 1 }, count: 3); _ = repeatElement(0, count: n); _ = n + 1 }
                    public func g(_ n: Int) { if n >= 0 { withUnsafeTemporaryAllocation(of: UInt8.self, capacity: n) { _ in } } }
                    """
                )
            ])
            #expect(listing.places.map { [$0.code, $0.reason] } == [["repeatElement(0, count: n)", "a count may be negative"]])
            #expect(listing.undecided.map(\.line) == [1, 2])
            #expect(listing.undecided.map(\.reason) == ["the result may not fit", "the count may be more than memory holds"])
        }

        static func change(_ node: Fleet.Trap.Node, _ body: (Fleet.Trap.Node) -> Void) {
            body(node)
            for child in node.children { change(child, body) }
        }

        @Test(arguments: [
            ("for x in a { _ = a[x] }", "for_each_stmt", "pattern"), ("for x in a { _ = a[x] }", "for_each_stmt", "parsed_sequence"), ("_ = a[3]", "assign_expr", "src"),
            ("_ = a[3]", "assign_expr", "dest"), ("_ = n > 0 ? a[3] : a[4]", "ternary_expr", "cond_expr"), ("_ = a.map { a[$0] }", "closure_expr", "body"),
            ("let b = a[3]; _ = b", "pattern_entry", "pattern"), ("if let x = Optional(a[3]) { _ = x }", "pattern", "initializer"), ("_ = n + 1", "binary_expr", "args"),
        ]) func `a statement the compiler wrote without one of its parts holds no place`(_ line: Swift.String, _ kind: Swift.String, _ key: Swift.String) throws {
            let module = try Main.module("public func f(_ a: [Int], _ n: Int) { \(line) }")
            #expect(!Fleet.Trap.Listing.of([module]).all.isEmpty)
            for file in module.files { Self.change(file.tree) { node in if node.kind == kind { node.parts.removeAll { $0.key == key } } } }
            #expect(Fleet.Trap.Listing.of([module]).all.isEmpty)
        }

        @Test func `a number of a type the tool does not know may not fit`() throws {
            let module = try Main.module("public func f(_ a: Int8) -> Int { Int(a) }")
            #expect(Fleet.Trap.Listing.of([module]).all.isEmpty)
            for file in module.files { Self.change(file.tree) { node in if node.type == "$ss4Int8VD" { node.texts["type"] = "$s3Odd4WideVD" } } }
            #expect(Fleet.Trap.Listing.of([module]).places.map(\.code) == ["Int(a)"])
        }

        @Test func `a call that hands over two types for one, or a default the compiler did not write, is judged without them`() throws {
            let low = "public func over<T: BinaryInteger>(_ a: T, _ b: T, _ c: Int = 2) -> UInt8 { UInt8(a / b) &+ UInt8(truncatingIfNeeded: c) }"
            let below = try Main.module(low, named: "low")
            let user = try Main.module("import low\npublic func f(_ a: UInt8, _ b: UInt8) -> UInt8 { over(a, 3) }", over: low)
            let modules = [.init(name: "low", package: "low", own: false, files: below.files), user]
            #expect(Fleet.Trap.Listing.of(modules).all.isEmpty)
            for file in below.files { Self.change(file.tree) { node in if node.name == "c" { node.parts.removeAll { $0.key == "expression" } } } }
            #expect(Fleet.Trap.Listing.of(modules).all.isEmpty)
            for file in user.files { Self.change(file.tree) { node in if node.kind == "integer_literal_expr" { node.texts["type"] = "$sSiD" } } }
            #expect(Fleet.Trap.Listing.of(modules).all.map(\.code) == ["over(a, 3)"])
        }

        @Test func `a type is generic or abstract only by the compiler's name for it`() {
            typealias Reading = Fleet.Trap.Reading
            #expect(["$sxD", "$sq_D", "$sqd_0_D", "$sSiD", "x"].map(Reading.generic) == [true, true, true, false, false])
            #expect(["$sxD", "$sqd_0_D", "$sq0_D", "$sSl_pD", "$sSiD", "x"].map(Reading.abstract) == [true, true, true, true, false, false])
            #expect(["$s5IndexSlQy_D", "$s5IndexSlQyd__D", "$s5IndexSlQzD", "$s5IndexSlQzmD"].allSatisfy(Reading.abstract))
            #expect(["$sSay5IndexSlQy_GD", "$sSiSg_D", "$s5QueryVD"].allSatisfy { !Reading.abstract($0) })
            #expect(["$s9Component8Geometry5ShapePQzD", "$s5Grain8Geometry5ShapePQy_D", "$s9Component8Geometry5ShapePQyd__D"].allSatisfy(Reading.abstract))
            #expect(["AG", "AbG", "ABG", "SG", "S1G", "SiG", "3AGGG", "2GG"].map { Reading.bound($0[...]) } == [false, false, true, false, false, true, true, false])
            #expect(["$sSay9Component8Geometry5ShapePQzGD", "$s8Geometry5PointVySiGD", "$s8Geometry5PointVD"].allSatisfy { !Reading.abstract($0) })
        }

        @Test func `an index that has one known end can miss a collection the caller may leave empty`() throws {
            let reading = Fleet.Trap.Reading(index: .init(), parameters: ["c"])
            let base = try Fleet.Trap.Node.read(#"{"_kind": "declref_expr", "type": "$sSaySiGD", "decl": {"base_name": "c"}}"#)
            let place = try Fleet.Trap.Node.read(#"{"_kind": "declref_expr", "type": "$sSiD", "decl": {"base_name": "x"}}"#)
            func missing(_ low: Swift.Int128?, _ high: Swift.Int128?, _ roots: Swift.Set<Swift.String> = ["x"]) -> Swift.Set<Swift.String>? {
                var facts = Fleet.Trap.Facts()
                facts.open["c"] = "c"
                facts.reaches["x"] = .init(low: low, high: high, roots: roots)
                return reading.missing(base, place, facts)
            }
            #expect(missing(0, nil) == ["c", "x"])
            #expect(missing(nil, 3) == ["c", "x"])
            #expect(missing(-1, 3) == ["x"])
            #expect(missing(nil, nil) == nil)
            #expect(missing(0, 3, ["c"]) == nil)
        }

        @Test func `values that are all constant come from no caller`() {
            let reading = Fleet.Trap.Reading(index: .init())
            let three = Fleet.Trap.Node(kind: "integer_literal_expr")
            #expect(reading.opened([], .init()) == nil)
            #expect(reading.opened([three], .init()) == nil)
        }

        @Test func `a wait with a label the tool does not know is not called short`() {
            let reading = Fleet.Trap.Reading(index: .init())
            let argument = Fleet.Trap.Node(kind: "default_argument_expr")
            let other = Fleet.Trap.Node(kind: "nil_literal_expr")
            #expect(reading.awaits([argument, other], ["for", "tolerance"], .init()))
            #expect(reading.awaits([argument, other], ["for", "clock"], .init()))
            #expect(!reading.awaits([argument, other], ["for", "leeway"], .init()))
            #expect(!reading.awaits([argument], ["nanoseconds"], .init()))
            #expect(!reading.awaits([], [], .init()))
        }

        @Test func `an index below the smaller of a number and the count is no place, and below the larger it is`() throws {
            let places = try Main.places(
                """
                public func low(_ a: [Int], _ n: UInt) -> Int { let n = min(Int(clamping: n), a.count); var s = 0; for i in 0..<n { s &+= a[i] }; return s }
                public func part(_ a: [Int], _ n: UInt) -> ArraySlice<Int> { a[..<min(Int(clamping: n), a.count)] }
                public func span(_ a: [Int], _ n: UInt) -> ArraySlice<Int> { a[0..<min(Int(clamping: n), a.count)] }
                public func high(_ a: [Int], _ n: UInt) -> Int { let n = max(Int(clamping: n), a.count); var s = 0; for i in 0..<n { s &+= a[i] }; return s }
                public func more(_ a: [Int], _ n: UInt) -> ArraySlice<Int> { a[..<max(Int(clamping: n), a.count)] }
                public func other(_ a: [Int], _ b: [Int], _ n: UInt) -> ArraySlice<Int> { a[..<min(Int(clamping: n), b.count)] }
                """
            )
            #expect(places == ["index a[i]", "index a[..<max(Int(clamping: n), a.count)]", "index a[..<min(Int(clamping: n), b.count)]"])
        }

        @Test func `a count that rises at most once in a pass stays within what the loop walks, and one that rises twice does not`() throws {
            let places = try Main.places(
                """
                public func kept(_ a: inout [Int]) -> ArraySlice<Int> {
                    var kept = 0
                    for i in 0..<a.count where a[i] > 0 { a[kept] = a[i]; kept += 1 }
                    return a[..<kept]
                }
                public func twice(_ a: inout [Int]) { var kept = 0; for i in 0..<a.count { a[kept] = i; kept += 1; if i > 3 { kept += 1 } } }
                public func started(_ a: inout [Int]) { var kept = 1; for i in 0..<a.count { a[kept] = i; kept += 1 } }
                public func nested(_ a: inout [Int]) { var kept = 0; for i in 0..<a.count { a[kept] = i; for _ in 0..<2 { kept += 1 } } }
                public func after(_ a: inout [Int]) { var kept = 0; for i in 0..<a.count { kept += 1; a[kept] = i } }
                public func called(_ a: inout [Int]) { var kept = 0; func more() { kept += 1 }; for i in 0..<a.count { a[kept] = i; more(); kept += 1 } }
                """
            )
            #expect(places == ["index a[kept]", "index a[kept]", "index a[kept]", "index a[kept]", "arithmetic kept += 1", "index a[kept]"])
        }

        @Test func `a power of two of a constant is a count, and one of a place that may pass the width is not`() throws {
            let places = try Main.places(
                """
                enum Table { static var bits: Int { 10 } }
                public func table() -> [Int] { [Int](repeating: 0, count: 1 << Table.bits) }
                public func small(_ n: UInt8) -> [Int] { [Int](repeating: 0, count: 1 << Int(n & 31)) }
                public func wide(_ n: UInt8) -> [Int] { [Int](repeating: 0, count: 1 << Int(n & 63)) }
                public func below(_ n: Int8) -> [Int] { [Int](repeating: 0, count: -1 << Int(n & 3)) }
                """
            )
            #expect(places == ["precondition [Int](repeating: 0, count: 1 << Int(n & 63))", "precondition [Int](repeating: 0, count: -1 << Int(n & 3))"])
        }
    }
#endif
