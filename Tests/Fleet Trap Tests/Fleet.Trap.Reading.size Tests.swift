#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Reading.size Tests` {
        static func split(_ source: Swift.String) throws -> (findings: [Swift.String], undecided: [Swift.String]) {
            try `Fleet.Trap Tests`.split(source)
        }

        @Test func `a condition that is written true, or that a test before it shows, is no place`() throws {
            let split = try Self.split(
                """
                public func f(_ a: Int, _ b: Int, _ s: String, _ t: String, _ ready: Bool) {
                    assert(true)
                    if a <= b { precondition(a <= b); precondition(b >= a) }
                    if a < b { precondition(a < b); precondition(a != b) }
                    if a == b { precondition(a >= b) }
                    if nil != Int(s) { precondition(a * 2 < b) }
                    precondition(ready)
                    precondition(s == t)
                    precondition(3 ~= a)
                }
                """
            )
            #expect(split.undecided.isEmpty)
            #expect(
                split.findings.filter { $0.hasPrefix("precondition") } == [
                    "precondition precondition(a * 2 < b)", "precondition precondition(ready)", "precondition precondition(s == t)",
                    "precondition precondition(3 ~= a)",
                ]
            )
        }

        @Test func `a condition a function of our own answers is a finding where the caller hands over what it reads`() throws {
            let split = try Self.split(
                """
                public struct Row { public var cells: [Bool]; public subscript(_ i: Int) -> Bool { i > cells.count } }
                func odd(_ a: Int) -> Bool { a % 2 == 1 }
                public func f(_ a: Int) { precondition(odd(a)) }
                public func g(_ a: Int) { precondition(!odd(a)) }
                public func h(_ a: Int, _ row: Row) { precondition(row[a]) }
                public func k(_ a: Int, _ b: Int) { for _ in 0..<b.magnitude { precondition(odd(a)) } }
                """
            )
            #expect(split.findings == ["precondition precondition(odd(a))", "precondition precondition(!odd(a))", "precondition precondition(row[a])"])
            #expect(split.undecided == ["precondition precondition(odd(a))"])
        }

        @Test func `a value a range contains lies between its ends, also where the ends are names`() throws {
            let split = try Self.split(
                """
                public func f(_ a: [Int], _ x: Int, _ low: Int, _ high: Int) {
                    if (low..<high).contains(x) { precondition(low <= x); precondition(x < high) }
                    if (low...high).contains(x) { precondition(x <= high); precondition(x < high) }
                    if (1...9).contains(x) { precondition(x > 0); _ = 90 / x }
                }
                """
            )
            #expect(split.findings == ["range low..<high", "range low...high"])
            #expect(split.undecided == ["precondition precondition(x < high)"])
        }

        @Test func `a value or the least of another one is known where a closure or a clamp gives it`() throws {
            let split = try Self.split(
                """
                public func f(_ a: UInt8?, _ b: Int) {
                    _ = UInt8(a.map { x in Int(x) } ?? 0)
                    _ = UInt8(a.map { x in let y = Int(x); return y } ?? 0)
                    _ = 300 - UInt16(UInt8(clamping: b))
                }
                """
            )
            #expect(split.findings.isEmpty)
            #expect(split.undecided == ["conversion UInt8(a.map { x in let y = Int(x); return y } ?? 0)"])
        }

        @Test func `a step of an array's index is a finding where the caller hands over the last one, and undecided after a test`() throws {
            let split = try Self.split(
                """
                public func f(_ a: [Int], _ x: Int, _ y: Int, _ z: Int, _ w: Int) {
                    if w > 0 { _ = a.index(before: w) }
                    if w < 9 { _ = a.index(after: w) }
                    _ = a.index(before: x)
                    _ = a.index(after: y)
                    if z % 2 == 0 { _ = a.index(after: z) }
                    if a.count > 3 { _ = a.index(before: a.count) }
                }
                """
            )
            #expect(split.findings == ["arithmetic a.index(before: x)", "arithmetic a.index(after: y)"])
            #expect(split.undecided == ["arithmetic a.index(after: z)"])
        }

        @Test func `a cast of bits between words is no place, and one to a number with a point is`() throws {
            let split = try Self.split("public func f(_ a: Int, _ b: Double) { _ = unsafeBitCast(a, to: UInt.self); _ = unsafeBitCast(a, to: Double.self); _ = unsafeBitCast(b, to: Int.self) }")
            #expect(split.findings.isEmpty)
            #expect(split.undecided == ["unseen unsafeBitCast(a, to: Double.self)", "unseen unsafeBitCast(b, to: Int.self)"])
        }

        @Test func `memory filled for a count is a place where the count may be negative, and the distance of two pointers is none`() throws {
            let split = try Self.split(
                """
                public func f(_ p: UnsafeMutablePointer<Int>, _ q: UnsafePointer<Int>, _ r: UnsafeMutableRawPointer, _ n: Int, _ m: Int, _ u: UInt8) {
                    p.initialize(repeating: 0, count: n)
                    p.initialize(repeating: 0, count: Int(u))
                    if m > -5 { p.update(repeating: 0, count: m) }
                    r.initializeMemory(as: Int.self, repeating: 0, count: Int(u))
                    _ = UnsafeMutablePointer<Int>.allocate(capacity: Int(u))
                    _ = q[3]
                    p[4] = 1
                    _ = q.distance(to: q)
                }
                """
            )
            #expect(split.findings == ["precondition p.initialize(repeating: 0, count: n)"])
            #expect(split.undecided == ["precondition p.update(repeating: 0, count: m)", "unseen r.initializeMemory(as: Int.self, repeating: 0, count: Int(u))"])
        }

        @Test func `a duration of a number with a point, or of a wide number, is a place`() throws {
            let split = try Self.split(
                """
                public func f(_ d: Double, _ n: Int128, _ m: Int128, _ k: Int128, _ low: Int128, _ high: Int128, _ i: Int) {
                    _ = Duration.seconds(d)
                    _ = Duration.seconds(n)
                    if m < 5 { _ = Duration.seconds(m) }
                    if k < high, k > low { _ = Duration.seconds(k) }
                    _ = Duration.seconds(i)
                }
                """
            )
            #expect(split.findings == ["conversion Duration.seconds(d)", "arithmetic Duration.seconds(n)", "arithmetic Duration.seconds(m)"])
            #expect(split.undecided == ["arithmetic Duration.seconds(k)"])
        }

        @Test func `a sum, a product or a division is a finding only where the caller can hand over the values that trap`() throws {
            let split = try Self.split(
                """
                public func f(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ g: Int, _ x: Int, _ y: Int, _ s: [Int]) {
                    _ = a * b
                    if c < 0 { _ = x + c }
                    if d > -5, d < g { _ = y + d }
                    if e > -3 { _ = 10 / e }
                    if e > -3 { _ = s.prefix(e) }
                    _ = s.first!
                }
                """
            )
            #expect(split.findings == ["arithmetic a * b", "arithmetic x + c", "unwrap s.first!"])
            #expect(split.undecided == ["arithmetic y + d", "arithmetic 10 / e", "precondition s.prefix(e)"])
        }

        @Test func `a value an optional held is the caller's own, and so is the overflow of a sum with a name`() throws {
            let split = try Self.split(
                """
                public func f(_ o: Int?, _ a: Int, _ b: Int) {
                    if let v = o { _ = v + 1 }
                    let (sum, over) = a.addingReportingOverflow(b)
                    precondition(!over)
                    _ = sum
                }
                """
            )
            #expect(split.findings == ["arithmetic v + 1", "precondition precondition(!over)"])
            #expect(split.undecided.isEmpty)
        }

        @Test func `a cast after a test is undecided, and so is an unowned value of an object, where one anyone can set is a finding`() throws {
            let split = try Self.split(
                """
                public final class K {}
                public final class O {
                    public unowned var other: K
                    unowned let own: K
                    public init(_ k: K) { other = k; own = k; _ = 0 }
                    public func f(_ a: Any, _ n: Int) { _ = other; _ = own; if n > 3 { _ = a as! Int } }
                }
                """
            )
            #expect(split.findings == ["unowned other"])
            #expect(split.undecided == ["unowned own", "cast a as! Int"])
        }

        @Test func `a loop over a sequence of our own calls its steps, and the body of its catch may stand alone`() throws {
            let split = try Self.split(
                """
                public struct Steps: Sequence, IteratorProtocol {
                    var n: Int
                    public init(_ n: Int) { self.n = n }
                    public mutating func next() -> Int? { n -= 1; return n }
                }
                public func f(_ n: Int) { for _ in Steps(n) {} }
                """
            )
            #expect(split.findings + split.undecided == ["arithmetic n -= 1"])
        }

        @Test func `a catch does not know what the code before it wrote, and a test before the error is a test for what follows`() throws {
            let split = try Self.split(
                """
                func g() throws {}
                public func f(_ a: Int, _ b: Int) {
                    var i = 3
                    do { _ = 10 / i; i = 0; try g() } catch { _ = 11 / i }
                    do { if a > 3 { return }; try g() } catch {}
                    _ = a - 1
                    _ = b - 1
                }
                """
            )
            #expect(split.findings == ["arithmetic b - 1"])
            #expect(split.undecided == ["arithmetic 11 / i", "arithmetic a - 1"])
        }

        @Test func `an entry of a dictionary, with a default or written, is no place`() throws {
            let split = try Self.split(
                """
                public func f(_ d: [String: Int], _ k: String) {
                    var own = d
                    _ = own[k, default: 3]
                    own[k] = 1
                    own[k]? = 2
                    own[k, default: 0] &+= 1
                    _ = Dictionary(uniqueKeysWithValues: [(1, 2)])[1]
                }
                """
            )
            #expect(split.findings + split.undecided == ["precondition Dictionary(uniqueKeysWithValues: [(1, 2)])"])
        }

        @Test func `a letter's digit and its ASCII number are small`() throws {
            let split = try Self.split("public func f(_ c: Character) { if let v = c.asciiValue { _ = v + 128 }; if let h = c.hexDigitValue { _ = UInt8(h) * 17; _ = UInt8(h) * 18 } }")
            #expect(split.findings.isEmpty)
            #expect(split.undecided == ["arithmetic UInt8(h) * 18"])
        }

        @Test func `a part of an array is within it where its ends are seen to be`() throws {
            let split = try Self.split(
                """
                public func f(_ a: [Int], _ i: Int, _ n: Int, _ m: Int, _ s: [Int]) {
                    if i >= 0, i < a.count { _ = a[0...i]; _ = a[...i]; _ = a[i...] }
                    if n >= 0, n <= a.count { _ = a[..<n]; _ = a[0..<n] }
                    if a.count >= 4 { _ = a[..<4]; _ = a[3...]; _ = a[(-1)...]; _ = a[5...] }
                    if m >= 1, m < a.count { _ = a[m - 1] }
                    if m < a.count { _ = a[m - 1] }
                    _ = s[0..<(n * 2)]
                    _ = s[(n * 2)...]
                    _ = s[...]
                }
                """
            )
            #expect(split.findings == ["index a[(-1)...]", "index a[m - 1]", "arithmetic m - 1", "range 0..<(n * 2)", "arithmetic n * 2"])
            #expect(split.undecided.filter { $0.hasPrefix("index") } == ["index a[5...]", "index s[0..<(n * 2)]", "index s[(n * 2)...]"])
        }

        @Test func `a part of a part is within it where its ends are seen to be`() throws {
            let split = try Self.split(
                """
                public func f(_ a: ArraySlice<Int>, _ i: Int, _ j: Int, _ n: Int) {
                    _ = a[a.startIndex...]
                    if i < a.endIndex, j <= i { _ = a[j...i]; _ = a[j..<i]; _ = a[i] }
                    _ = a[n * 2]
                    _ = a[n...]
                }
                """
            )
            #expect(split.findings == ["index a[n * 2]", "arithmetic n * 2"])
            #expect(split.undecided.filter { $0.hasPrefix("index") } == ["index a[n...]"])
        }

        @Test func `a position found in a text is within it`() throws {
            let split = try Self.split("public func f(_ s: String) { if let i = s.firstIndex(of: \"a\") { _ = s[i] }; _ = s[s.endIndex] }")
            #expect(split.findings.isEmpty)
            #expect(split.undecided == ["index s[s.endIndex]"])
        }

        @Test func `a range up to a count or to its start and more does not cross, and one up to its start and any other number may`() throws {
            let split = try Self.split(
                """
                struct Box { var count: Int; var name: String }
                func f(_ x: Int, _ n: Int, _ u: UInt8, _ box: Box) {
                    _ = x..<x + 3 + Int(u)
                    _ = x..<x + n
                    _ = x..<x + 1 - 5
                    _ = 0..<box.count
                }
                """
            )
            #expect((split.findings + split.undecided).filter { $0.hasPrefix("range") } == ["range x..<x + n", "range x..<x + 1 - 5"])
        }

        @Test func `a value chosen by an if is read in both its ways`() throws {
            let split = try Self.split("public func f(_ a: Int, _ b: Any) { let x = if a > 0 { b as! Int } else { 10 / a }; _ = x }")
            #expect(split.findings + split.undecided == ["cast b as! Int", "arithmetic 10 / a"])
        }

        @Test func `a subscript of another module is a place where nothing is known of it`() throws {
            let module = try `Fleet.Trap Tests`.module("import low\nfunc f(_ a: Low) -> Int { a[3] }", over: "public struct Low { public subscript(_ i: Int) -> Int { i } }")
            let listing = Fleet.Trap.Listing.of([module], reasons: ["t": []])
            #expect((listing.places + listing.undecided).map { "\($0.kind.rawValue) \($0.code)" } == ["unseen a[3]"])
        }

        @Test func `a call is no place where the value it hands over is seen to fit what the function asks`() throws {
            let split = try Self.split(
                """
                func low(_ n: Int) -> Int { precondition(n >= 0); return n }
                func high(_ n: Int) -> Int { precondition(n <= 999); return n }
                public func f(_ u: UInt8) { _ = low(Int(u) * 3); _ = high(Int(u) * 3) }
                """
            )
            #expect(split.findings.isEmpty)
            #expect(split.undecided.isEmpty)
        }

        @Test func `a value that shows a bound when it is read gives that bound to what follows, and one that may be nil does not`() throws {
            let split = try Self.split(
                """
                struct Row {
                    let cells: [Int]
                    var first: Int { precondition(cells.count > 2); return cells[0] }
                    var maybe: Int? { precondition(cells.count > 2); return cells.first }
                    func f() -> Int { _ = first; return cells[2] }
                    func g() -> Int { _ = maybe; return cells[2] }
                }
                """
            )
            #expect(split.findings.isEmpty)
            #expect(split.undecided.filter { !$0.hasPrefix("precondition") } == ["call first", "call maybe", "index cells[2]"])
        }
    }
#endif
