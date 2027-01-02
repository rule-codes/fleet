#if Command
    import Source
    import Source_Identity
    import Fleet
    import Fleet_Reason
    import Path
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap Tests` {
        static func module(_ source: Swift.String, over lower: Swift.String = "", named name: Swift.String = "t") throws -> Fleet.Trap.Module {
            let printed = try Printed.tree(of: source, over: lower, named: name)
            let tree = try Fleet.Trap.Node.read(printed)
            return .init(name: "t", package: "t", own: true, files: [(path: "t.swift", tree: tree, text: source)])
        }

        static func places(_ source: Swift.String, reasons: [Fleet.Reason] = []) throws -> [Swift.String] {
            let listing = try Fleet.Trap.Listing.of([module(source)], reasons: ["t": reasons])
            return (listing.places + listing.undecided + listing.stated).sorted { ($0.line, $0.column, $0.kind.rawValue) < ($1.line, $1.column, $1.kind.rawValue) }
                .map { "\($0.kind.rawValue) \($0.code)" }
        }

        static func split(_ source: Swift.String) throws -> (findings: [Swift.String], undecided: [Swift.String]) {
            let listing = try Fleet.Trap.Listing.of([module(source)])
            return (listing.places.map { "\($0.kind.rawValue) \($0.code)" }, listing.undecided.map { "\($0.kind.rawValue) \($0.code)" })
        }

        @Test func `a fraction stands for a handed type that names none or a generic one`() {
            let handed = Fleet.Trap.Handed(entry: .init(), types: ["generic": "x", "stated": "Si"]).standing(for: ["generic", "stated", "unnamed"])
            #expect(handed.types == ["generic": Fleet.Trap.Handed.fraction, "stated": "Si", "unnamed": Fleet.Trap.Handed.fraction])
        }

        @Test func `a force unwrap, try! and as! are places, and an unwrap after a nil check is not`() throws {
            let places = try Self.places(
                """
                func g() throws {}
                func f(_ a: Int?, _ b: Any, _ c: Int?) {
                    _ = a!
                    try! g()
                    _ = b as! Int
                    guard c != nil else { return }
                    _ = c!
                }
                """
            )
            #expect(places == ["unwrap a!", "try try! g()", "cast b as! Int"])
        }

        @Test func `fatalError, precondition and assert are places, and a condition that holds is not`() throws {
            let places = try Self.places(
                """
                func f(_ a: Int, _ b: UInt8) {
                    precondition(a > 0)
                    precondition(b >= 0)
                    assert(a < 10)
                    if a == 3 { fatalError() }
                }
                """
            )
            #expect(places == ["precondition precondition(a > 0)", "assertion assert(a < 10)", "fatal fatalError()"])
        }

        @Test func `an index is a place unless a guard or the loop's range shows it is within the collection`() throws {
            let places = try Self.places(
                """
                func f(_ a: [Int], _ i: Int, _ d: [Int: Int]) {
                    _ = a[i]
                    _ = d[i]
                    for j in 0..<a.count { _ = a[j] }
                    for j in a.indices { _ = a[j] }
                    for (j, _) in a.enumerated() { _ = a[j] }
                    if i >= 0, i < a.count { _ = a[i] }
                    if !a.isEmpty { _ = a[0]; _ = a[a.count - 1] }
                    let t = [1, 2, 3]
                    _ = t[2]
                }
                """
            )
            #expect(places == ["index a[i]"])
        }

        @Test func `arithmetic and conversions are places unless the values they can have fit`() throws {
            let places = try Self.places(
                """
                func f(_ a: Int, _ b: UInt8, _ c: Double, _ d: [Int]) {
                    _ = a + 1
                    _ = -a
                    _ = a / a
                    _ = a / 2
                    _ = Int(b) * 256
                    _ = d.count + 1
                    _ = c * c
                    _ = a &+ a
                    var n = 0
                    for _ in d { n += 1 }
                    _ = UInt8(a)
                    _ = Int(c)
                    _ = UInt8(a & 0xFF)
                    _ = b + 1
                }
                """
            )
            #expect(
                places == [
                    "arithmetic a + 1", "arithmetic -a", "arithmetic a / a", "conversion UInt8(a)", "conversion Int(c)", "arithmetic b + 1",
                ]
            )
        }

        @Test func `a counter that starts at a literal and moves by one is no place, and one set from a value is`() throws {
            let places = try Self.places(
                """
                struct S {
                    var seen = 0
                    var base: Int
                    mutating func f() {
                        seen += 1
                        base += 1
                    }
                }
                """
            )
            #expect(places == ["arithmetic base += 1"])
        }

        @Test func `a bit width and a type's largest value are known`() throws {
            let places = try Self.places(
                """
                func f(_ a: UInt) {
                    _ = a / UInt(UInt.bitWidth)
                    _ = UInt(Int.max)
                    _ = UInt(a.nonzeroBitCount)
                }
                """
            )
            #expect(places == [])
        }

        @Test func `what is marked unavailable for every platform holds no place`() throws {
            let places = try Self.places(
                """
                public struct S {
                    var v = 0
                    public subscript(_ i: Int) -> Int {
                        @available(*, unavailable)
                        get { fatalError() }
                        set { v = i + newValue }
                    }
                    @available(*, unavailable)
                    public var w: Int { fatalError() }
                }
                @available(*, unavailable)
                public func f() { fatalError() }
                @available(*, unavailable)
                extension S { public func g() { fatalError() } }
                @available(*, deprecated)
                public func h(_ a: Int) { _ = a + 2 }
                public func k(_ s: inout S) { s[1] = 2 }
                """
            )
            #expect(places == ["arithmetic i + newValue", "arithmetic a + 2"])
        }

        @Test func `a range whose bounds can cross is a place`() throws {
            let places = try Self.places(
                """
                func f(_ a: Int, _ d: [Int]) {
                    _ = 0..<a
                    _ = 0..<d.count
                    _ = a...
                }
                """
            )
            #expect(places == ["range 0..<a"])
        }

        @Test func `a read of an unowned reference is a place`() throws {
            let places = try Self.places(
                """
                final class K {
                    unowned let other: K
                    init(_ other: K) { self.other = other }
                    func f() -> K { other }
                }
                """
            )
            #expect(places == ["unowned other"])
        }

        @Test func `a call to a function with a stated precondition is a place of the caller, and one without is not`() throws {
            let places = try Self.places(
                """
                func checked(_ a: Int) { precondition(a > 0) }
                func plain(_ a: Int) -> Int { a &+ 1 }
                func f(_ a: Int) { checked(a); _ = plain(a) }
                """
            )
            #expect(places == ["precondition precondition(a > 0)", "call checked(a)"])
        }

        @Test func `a call of a closure, a protocol requirement or an overridable method is no place by itself`() throws {
            let places = try Self.places(
                """
                protocol P { func need() }
                open class C { public init() {}; open func over() {} }
                func f(_ g: () -> Void, _ p: any P, _ c: C, _ a: [Int]) {
                    g()
                    p.need()
                    c.over()
                    _ = a.count
                    _ = a.sorted()
                }
                """
            )
            #expect(places == [])
        }

        @Test func `an index found by a search, a removed suffix and a delegating initializer are no places`() throws {
            let places = try Self.places(
                """
                struct S {
                    var a: Int
                    init(_ a: Int) { self.a = a }
                    init() { self.init(1) }
                }
                func f(_ t: Substring, _ a: [Int]) {
                    if let i = a.lastIndex(of: 1) { _ = a[..<i]; _ = a[a.index(after: i)...] }
                    var u = t
                    if u.hasSuffix(".git") { u.removeLast(4) }
                    _ = a.dropLast()
                }
                """
            )
            #expect(places == [])
        }

        @Test func `a call into another package is a place when its argument can trap there, and not for a trap of the callee's own`() throws {
            let source = """
                public func element(_ a: [Int], _ i: Int) -> Int { a[i] }
                public func through(_ a: [Int], _ i: Int) -> Int { element(a, i) }
                public func own(_ a: [Int]) -> Int { let b = a.reduce(0, &+); return b + 1 }
                public func stated(_ a: Int) { precondition(a > 0) }
                """
            let low = try Self.module(source, named: "low")
            let user = try Self.module(
                "import low\npublic func g(_ a: [Int], _ i: Int) { _ = element(a, i) }\npublic func h(_ a: [Int], _ i: Int) { _ = through(a, i); _ = own(a) }\npublic func j(_ i: Int) { stated(i) }",
                over: source
            )
            let listing = Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: false, files: low.files), user])
            #expect(listing.places.map(\.code) == ["element(a, i)", "through(a, i)", "stated(i)"])
            #expect(listing.undecided.map(\.code) == ["own(a)"])
        }

        @Test func `an index that a loop moves behind each hit stays within the collection`() throws {
            let places = try Self.places(
                """
                func f(_ a: [Int], _ t: Substring) {
                    var start = a.startIndex
                    while let end = a[start...].firstIndex(of: 0) {
                        _ = a[start..<end]
                        start = a.index(after: end)
                    }
                    var next = 0
                    while next + 1 < a.count {
                        _ = a[next]
                        let copy = next
                        _ = a[copy]
                        next += 2
                    }
                    if let found = t.firstRange(of: "://") { _ = t[found.upperBound...] }
                }
                """
            )
            #expect(places == [])
        }

        @Test func `an index a loop moves on without a bound, and a slice read by its count, are places`() throws {
            let places = try Self.places(
                """
                func f(_ a: [Int], _ s: ArraySlice<Int>) {
                    var start = a.startIndex
                    while let end = a[start...].firstIndex(of: 0) { start = end + 2 }
                    for i in 0..<s.count { _ = s[i] }
                    if !s.isEmpty { _ = s[0] }
                    for i in s.indices { _ = s[i] }
                }
                """
            )
            #expect(places == ["index a[start...]", "index s[i]", "index s[0]"])
        }

        @Test func `a continuation resumed once on each path is no place, and one that can be resumed twice is`() throws {
            let places = try Self.places(
                """
                final class Box { var kept: CheckedContinuation<Int, Never>? }
                func once(_ x: Bool) async -> Int {
                    await withCheckedContinuation { c in if x { c.resume(returning: 1); return }; c.resume(returning: 2) }
                }
                func twice() async -> Int { await withCheckedContinuation { c in c.resume(returning: 3); c.resume(returning: 4) } }
                func looped() async -> Int { await withCheckedContinuation { c in for _ in 0..<2 { c.resume(returning: 5) } } }
                func maybe(_ x: Bool) async -> Int {
                    await withCheckedContinuation { c in if x { c.resume(returning: 6) }; c.resume(returning: 7) }
                }
                func each(_ a: [Int]) async -> Int { await withCheckedContinuation { c in a.forEach { _ in c.resume(returning: 8) } } }
                func stored(_ x: Box) async -> Int { await withCheckedContinuation { c in x.kept = c; c.resume(returning: 9) } }
                """
            )
            #expect(!places.contains("unseen c.resume(returning: 1)"))
            for number in [4, 5, 7, 8, 9] { #expect(places.contains("unseen c.resume(returning: \(number))")) }
        }

        @Test func `a step by one below a bound is no place, and a step at the bound or without one is`() throws {
            let places = try Self.places(
                """
                struct Slot: Comparable {
                    var raw: UInt
                    static var one: Slot { Slot(raw: 1) }
                    static func < (l: Slot, r: Slot) -> Bool { l.raw < r.raw }
                    static func += (l: inout Slot, r: Slot) { precondition(l.raw < 9); l.raw &+= r.raw }
                }
                func below(_ end: Slot) { var s = Slot(raw: 0); while s < end { s += .one } }
                func most(_ end: Slot) { var t = Slot(raw: 0); while t <= end { t += .one } }
                func free(_ u: inout Slot) { u += .one }
                """
            )
            #expect(places == ["precondition precondition(l.raw < 9)", "call t += .one", "call u += .one"])
        }

        @Test func `a call that passes nothing is no place, and one that passes a value to a precondition is`() throws {
            let places = try Self.places(
                """
                struct Q {
                    var n = 1
                    init() { precondition(n > 1) }
                    init(_ k: Int) { precondition(k > 0); n = k }
                }
                func f() { _ = Q(); _ = Q(0) }
                func sum(_ a: String?) { _ = (a.map { $0.utf8.count + 1 } ?? 0) + 2 }
                func room(_ n: Int) { var a: [Int] = []; a.reserveCapacity(n) }
                """
            )
            #expect(places == ["precondition precondition(n > 1)", "precondition precondition(k > 0)", "call Q(0)"])
        }

        @Test func `a place is a finding when an argument reaches the trap, and undecided when a test or another value stands before it`() throws {
            let split = try Self.split(
                """
                public func f(_ a: Int, _ d: [Int], _ o: Int?, _ x: Any, _ g: () throws -> Void) {
                    _ = o!
                    _ = x as! Int
                    try! g()
                    _ = d[a]
                    precondition(d.count > 3)
                }
                public func h(_ a: Int, _ b: UInt64, _ c: Double) { _ = 0..<a; _ = UInt8(b); _ = Int(c) }
                public func e(_ a: Int) { if a == 3 { fatalError() } }
                public func u(_ a: Int, _ d: [Int]) -> Int {
                    let found = d.reduce(0, &+)
                    guard a.isMultiple(of: 2) else { return d[found] }
                    return d[a]
                }
                """
            )
            #expect(
                split.findings == [
                    "unwrap o!", "cast x as! Int", "try try! g()", "index d[a]", "precondition precondition(d.count > 3)",
                    "range 0..<a", "conversion UInt8(b)", "conversion Int(c)", "fatal fatalError()",
                ]
            )
            #expect(split.undecided == ["index d[found]", "index d[a]"])
        }

        @Test func `a value a type keeps is free when its initializer takes it untested, and undecided when a test guards it`() throws {
            let split = try Self.split(
                """
                public struct Free { let n: Int; public init(_ n: Int) { self.n = n }; public func next() -> Int { n + 1 } }
                public struct Kept { let n: Int; public init?(_ n: Int) { guard n < 9 else { return nil }; self.n = n }; public func next() -> Int { n + 1 } }
                public struct Pile { private var items: [Int] = []; public mutating func pop() -> Int { items.removeLast() } }
                """
            )
            #expect(split.findings == ["arithmetic n + 1", "precondition items.removeLast()"])
            #expect(split.undecided == ["arithmetic n + 1"])
        }

        @Test func `a call is a finding when the caller hands on a free argument, and undecided when it hands on a value of its own`() throws {
            let split = try Self.split(
                """
                func checked(_ a: Int) { precondition(a > 0) }
                public func free(_ a: Int) { checked(a) }
                public func own(_ a: [Int]) { let n = a.reduce(0, &+); checked(n) }
                public func exact(_ a: UInt) { guard let n = Int(exactly: a) else { return }; _ = n; _ = Int(a) }
                public struct Header { var n: Int; init(n: Int) { self.n = n }; public func check() { precondition(n > 0) } }
                public func header(_ h: Header) { h.check() }
                public func sum(_ a: UInt, _ b: UInt) -> UInt { let r = a.addingReportingOverflow(b); precondition(!r.overflow); return r.partialValue }
                """
            )
            #expect(split.findings == ["precondition precondition(a > 0)", "call checked(a)", "precondition precondition(!r.overflow)"])
            #expect(split.undecided == ["call checked(n)", "precondition precondition(n > 0)", "call h.check()"])
        }

        @Test func `an estimate a caller's sequence gives can be negative, and the estimate of an array and a count cannot, however large the count`() throws {
            let split = try Self.split(
                """
                public func a<S: Sequence>(_ s: S) -> UInt { UInt(s.underestimatedCount) }
                public func b(_ s: AnySequence<Int>) -> UInt { UInt(s.underestimatedCount) }
                public func c<S: Sequence>(_ s: S) -> UInt { s.underestimatedCount < 0 ? 0 : UInt(s.underestimatedCount) }
                public func d(_ s: [Int]) -> UInt { UInt(s.underestimatedCount) }
                public func e<C: Collection>(_ c: C) -> UInt { UInt(c.count) }
                public func j<C: Collection>(_ c: C) -> Int { c.count + 1 }
                public func g<S: Sequence, T: Sequence>(_ s: S, _ t: T) -> Int { s.underestimatedCount + t.underestimatedCount }
                public func h<S: Sequence>(_ s: S) -> UInt { UInt(s.lazy.map { $0 }.underestimatedCount) }
                public func i(_ s: [Int]) -> UInt { UInt(s.lazy.map { $0 }.underestimatedCount) }
                extension Sequence { public func most() -> UInt { UInt(underestimatedCount) } }
                """
            )
            #expect(
                split.findings == [
                    "conversion UInt(s.underestimatedCount)", "conversion UInt(s.underestimatedCount)", "arithmetic s.underestimatedCount + t.underestimatedCount",
                    "conversion UInt(underestimatedCount)",
                ]
            )
            #expect(split.undecided == ["arithmetic c.count + 1", "conversion UInt(s.lazy.map { $0 }.underestimatedCount)"])
        }

        @Test func `the bit width of a caller's integer and the first index of a range have no bound of ours`() throws {
            let places = try Self.places(
                """
                public func a<T: FixedWidthInteger>(_ t: T) -> UInt8 { UInt8(T.bitWidth) }
                public func b<T: BinaryInteger>(_ t: T) -> UInt8 { UInt8(t.trailingZeroBitCount) }
                public func c(_ t: Int) -> UInt8 { UInt8(Int.bitWidth) & UInt8(t.trailingZeroBitCount) }
                public func d(_ r: Range<Int>) -> UInt { UInt(r.startIndex) }
                public func e(_ a: ArraySlice<Int>, _ b: UnsafeBufferPointer<Int>) -> UInt { UInt(a.startIndex) + UInt(b.startIndex) }
                public func g<C: Collection>(_ c: C) -> UInt where C.Index == Int { UInt(c.startIndex) }
                """
            )
            #expect(
                places == [
                    "conversion UInt8(T.bitWidth)", "conversion UInt8(t.trailingZeroBitCount)", "conversion UInt(r.startIndex)", "conversion UInt(c.startIndex)",
                ]
            )
        }

        @Test func `a total requirement on a generic value, and a loop over a generic sequence, are no places`() throws {
            let split = try Self.split(
                """
                func f<T: BinaryInteger>(_ v: T, _ n: T) -> T { v << n }
                func g<S: Sequence>(_ s: S) { for _ in s {} }
                func h<C: Collection>(_ c: C) -> Int { c.count }
                func i(_ a: [Int]) { for _ in a {} }
                func j(_ a: (some Equatable)?) { _ = a.map { _ in 1 } }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == [])
        }

        @Test func `a number of splits, a character that may not be ASCII, a byte count and a wide number are places`() throws {
            let split = try Self.split(
                """
                public func f(_ s: String, _ n: Int, _ u: Unicode.Scalar, _ p: UnsafeRawPointer, _ w: UInt128, _ i: String.Index) {
                    _ = s.split(separator: " ", maxSplits: 1)
                    _ = s.split(separator: " ", maxSplits: n)
                    _ = UInt8(ascii: "a")
                    _ = UInt8(ascii: u)
                    _ = unsafe UnsafeRawBufferPointer(start: p, count: 4)
                    _ = Int128(w)
                    _ = s.distance(from: s.startIndex, to: s.endIndex)
                    _ = s.distance(from: s.startIndex, to: i)
                }
                public func g(_ p: UnsafeRawPointer, _ n: Int) { unsafe h(RawSpan(_unsafeStart: p, byteCount: n)) }
                public func h(_ s: borrowing RawSpan) {}
                """
            )
            #expect(
                split.findings == [
                    "precondition s.split(separator: \" \", maxSplits: n)", "precondition UInt8(ascii: u)", "conversion Int128(w)",
                    "index s.distance(from: s.startIndex, to: i)", "precondition RawSpan(_unsafeStart: p, byteCount: n)",
                ]
            )
            #expect(split.undecided == [])
        }

        @Test func `a local unowned reference is undecided`() throws {
            let split = try Self.split("final class K { func g() { unowned let me = self; _ = me } }")
            #expect(split.findings == [])
            #expect(split.undecided == ["unowned me"])
        }

        @Test func `a dependency's trap reached through a local, the receiver's state or a generic value is undecided, not left out`() throws {
            let source = """
                public struct Pile { var items: [Int] = []; public init(_ a: [Int]) { items = a + a }; public mutating func pop() -> Int { items.removeLast() } }
                public func element(_ a: [Int], _ i: Int) -> Int { a[i] }
                public func sum<T: Numeric>(_ a: T, _ b: T) -> T { a + b }
                """
            let low = try Self.module(source, named: "low")
            let user = try Self.module(
                """
                import low
                public func g(_ a: [Int]) { var pile = Pile(a); _ = pile.pop() }
                public func h(_ a: [Int]) { let place = a.reduce(0, &+); _ = element(a, place) }
                public func k(_ a: Int) { _ = sum(a, 1) }
                """,
                over: source
            )
            let listing = Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: false, files: low.files), user])
            #expect(listing.places.map(\.code) == ["sum(a, 1)"])
            #expect(listing.undecided.map(\.code) == ["pile.pop()", "element(a, place)"])
        }

        @Test func `values at the ends of the widest integers are read without an overflow of the tool's own`() throws {
            let split = try Self.split(
                """
                public func f(_ a: Int128, _ n: Int128, _ u: UInt128) {
                    var up = a
                    var down = a
                    while up < n { up += 1; down -= 1 }
                    for i in a..<n { _ = i }
                    if n > Int128.max { _ = n }
                    if a < Int128.min { _ = a }
                    if a != Int128.max { _ = a }
                    _ = Int128(bitPattern: u)
                    _ = Int128(truncatingIfNeeded: a)
                    let most = Int128.max
                    if most != Int128.max { _ = most }
                }
                public func g(_ a: Int128) -> Int128 { -a }
                public func h(_ a: Int128) -> Int128 { abs(a) }
                public func i(_ a: Int128) -> Int128 { -(-a) }
                public func j(_ a: Int128) -> Int128 { a % Int128.min }
                """
            )
            #expect(split.findings == ["range a..<n", "arithmetic -a", "arithmetic abs(a)", "arithmetic -a"])
        }

        @Test func `an argument of an internal function is an input only where a caller hands on one it did not test`() throws {
            let split = try Self.split(
                """
                func bounded(_ a: Int) -> UInt { UInt(a) }
                public func loop() { for i in 0..<8 { _ = bounded(i) } }
                func tested(_ a: [Int]) -> Int { a[0] }
                public func guarded(_ a: [Int]) -> Int { guard a.count == 1 else { return 0 }; return tested(a) }
                package func handed(_ a: Int) -> UInt { UInt(a) }
                func between(_ a: Int) -> UInt { handed(a) }
                public func open(_ a: Int) -> UInt { between(a) }
                func unused(_ a: Int) -> UInt { UInt(a) }
                func ping(_ a: Int, _ x: Bool) -> UInt { if x { return pong(a, x) } else { return UInt(a) } }
                func pong(_ a: Int, _ x: Bool) -> UInt { ping(a, x) }
                """
            )
            #expect(split.findings == ["conversion UInt(a)"])
            #expect(split.undecided == ["conversion UInt(a)", "conversion UInt(a)"])
        }

        @Test func `a value a type keeps is an input of an internal method only where a caller did not test it`() throws {
            let split = try Self.split(
                """
                public struct S {
                    public var n: Int
                    public init(_ n: Int) { self.n = n }
                    func next() -> Int { n + 1 }
                    public func most() -> Int { guard n < 9 else { return 0 }; return next() }
                    func last() -> Int { n - 1 }
                    public func least() -> Int { last() }
                    var half: Int { n * 2 }
                    public var twice: Int { half }
                }
                """
            )
            #expect(split.findings == ["arithmetic n - 1", "arithmetic n * 2"])
            #expect(split.undecided == ["arithmetic n + 1"])
        }

        @Test func `a comparison of generic values, also inside an optional, a tuple or an array, is no place`() throws {
            let split = try Self.split(
                """
                public struct Box<Value: Comparable>: Equatable { public static func == (l: Self, r: Self) -> Bool { true } }
                public func f<T: Comparable, C: Collection>(_ a: T?, _ b: T, _ n: Int, _ d: [T], _ x: Box<T>?, _ c: C, _ e: C.Element?, _ o: Int?, _ p: UnsafePointer<T>)
                where C.Element: Equatable {
                    _ = a == b
                    _ = (b, n) < (b, n)
                    _ = d == d
                    _ = e != e
                    _ = a == nil
                    _ = x == x
                    _ = o == n
                    _ = p == p
                    _ = c.startIndex != c.endIndex
                    _ = (n, n) < (n, n)
                }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == [])
        }

        @Test func `a closure or a conformance that traps is listed where it is written, and the call of it is not`() throws {
            let low = """
                public protocol Named { var name: String { get }; func at(_ i: Int) -> Int }
                public func run(_ f: (Int) -> Int, _ n: some Named) -> String { _ = f(3); return n.name }
                """
            let user = """
                import low
                public struct Loud: Named, CustomStringConvertible {
                    let a: [Int]
                    public init(_ a: [Int]) { self.a = a }
                    public var name: String { a.isEmpty ? "" : "\\(a.first!)\\(a[1])" }
                    public var description: String { "\\(a[0])" }
                    public func at(_ i: Int) -> Int { a[i] }
                }
                public func use(_ a: [Int]) -> String { run({ a[$0] }, Loud(a)) }
                """
            let below = try Self.module(low, named: "low")
            let alone = Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: true, files: below.files)])
            #expect((alone.places + alone.undecided).isEmpty)
            let listing = Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: false, files: below.files), try Self.module(user, over: low)])
            #expect((listing.places + listing.undecided).map(\.code).sorted() == ["a[$0]", "a[0]", "a[1]", "a[i]"])
        }

        @Test func `a generic function that hands over a bad value of its own is a finding, and one that hands on its argument is not`() throws {
            let split = try Self.split(
                """
                public func first<C: Collection>(_ c: C) -> C.Element { c[c.startIndex] }
                public func at<C: Collection>(_ c: C, _ i: C.Index) -> C.Element { c[i] }
                public func beyond<C: Collection>(_ c: C, _ i: C.Index) -> C.Element { c[c.index(after: i)] }
                public func plus<T: Numeric>(_ a: T, _ b: T) -> T { a + b }
                public func raised<T: Numeric>(_ a: T) -> T { a + 1 }
                public func total<T: Numeric>(_ a: [T]) -> T { a.reduce(.zero, +) }
                public func sum(_ a: Int) -> Int { plus(a, 1) }
                public func every<C: Collection>(_ c: C) -> [C.Element] {
                    var all: [C.Element] = []
                    var i = c.startIndex
                    while i < c.endIndex { all.append(c[i]); c.formIndex(after: &i) }
                    return all
                }
                public func narrow<T: BinaryInteger>(_ v: T) -> UInt8 { UInt8(v) }
                public func moved<C: MutableCollection>(_ c: inout C, _ i: UInt) where C.Index == Int {
                    guard let index = Int(exactly: i) else { return }
                    c.swapAt(index, index)
                }
                """
            )
            #expect(split.findings == ["index c[c.startIndex]", "arithmetic a + 1", "call plus(a, 1)", "conversion UInt8(v)"])
            #expect(split.undecided == ["index c[c.index(after: i)]", "arithmetic +", "index c.swapAt(index, index)"])
        }

        @Test func `a conversion to a generic integer, or of a number the tool does not know, is a place whatever type it comes from`() throws {
            let split = try Self.split(
                """
                public func whole<V: BinaryInteger>(_ part: V, _ share: Double) -> V { V((Double(part) * 100 / share).rounded()) }
                public func plain<V: BinaryInteger>(_ d: Double) -> V { V(d) }
                public func fixed<V: FixedWidthInteger>(_ e: Float) -> V { V(e) }
                public func given<V: BinaryInteger>(_ d: Double) -> V { .init(d * 2) }
                public func every<V: BinaryInteger>(_ d: [Double]) -> [V] { d.map(V.init(_:)) }
                public func moved<S: Strideable>(_ s: S, _ n: Double) -> S.Stride where S.Stride: BinaryInteger { S.Stride(n) }
                public func exact<V: BinaryInteger>(_ d: Double) -> V? { V(exactly: d) }
                public func code(_ u: Unicode.Scalar) -> UInt32 { UInt32(u) }
                public func back<V: BinaryInteger>(_ v: V) -> Double { Double(v) }
                extension BinaryInteger { public init(half h: Double) { self.init(h / 2) } }
                """
            )
            #expect(split.findings == ["conversion V(d)", "conversion V(e)", "conversion .init(d * 2)", "conversion S.Stride(n)", "conversion self.init(h / 2)"])
            #expect(split.undecided == ["conversion V((Double(part) * 100 / share).rounded())", "conversion V.init(_:)"])
        }

        #if os(Linux) && arch(x86_64)
            @Test func `the widest float is a number that may not fit`() throws {
                #expect(try Self.split("public func f(_ x: Float80) -> Int { Int(x) }").findings == ["conversion Int(x)"])
            }
        #endif

        @Test func `a requirement of our own given a value of the caller's own is undecided where a conformance can trap on it`() throws {
            let split = try Self.split(
                """
                public protocol Store { associatedtype E; var count: Int { get }; func at(slot i: Int) -> E; func plain(_ i: Int) -> Int }
                public struct Box: Store {
                    let a: [Int]
                    public init(_ a: [Int]) { self.a = a }
                    public var count: Int { a.count }
                    public func at(slot i: Int) -> Int { a[i] }
                    public func plain(_ i: Int) -> Int { i &+ 1 }
                }
                public func past<S: Store>(_ s: S) -> S.E { s.at(slot: s.count) }
                public func same<S: Store>(_ s: S, _ i: Int) -> S.E { s.at(slot: i) }
                public func total<S: Store>(_ s: S) -> Int { s.plain(s.count) }
                """
            )
            #expect(split.findings == ["index a[i]"])
            #expect(split.undecided == ["call s.at(slot: s.count)"])
        }

        static let scanner = """
            public struct Scan {
                @usableFromInline var offset = 0
                let source: [UInt8]
                public init(_ source: [UInt8]) { self.source = source }
                var isAtEnd: Bool { offset == source.count }
                public func peek() -> UInt8? { isAtEnd ? nil : source[offset] }
                public mutating func advance() { precondition(offset < source.count); offset += 1 }
                public var position: UInt { UInt(offset) }
            }

            """

        @Test func `a step of a scanner is safe right after it showed an element, and undecided after a change`() throws {
            let split = try Self.split(
                Self.scanner + """
                    public func one(_ s: inout Scan) { while let b = s.peek() { _ = b; s.advance() } }
                    public func other(_ s: inout Scan) { while s.peek() != nil { s.advance() } }
                    public func past(_ s: inout Scan) { while let b = s.peek() { guard b < 128 else { s.advance(); continue }; s.advance() } }
                    public func stays(_ s: inout Scan) { if let b = s.peek() { if b > 9 { s.advance() }; s.advance(/* if */) } }
                    public func two(_ s: inout Scan) { while let b = s.peek() { _ = b; s.advance(); s.advance( ) } }
                    public func given(_ s: inout Scan, _ f: (inout Scan) -> Void) { if let b = s.peek() { _ = b; f(&s); s.advance(/* f */) } }
                    public func set(_ s: inout Scan, _ o: Scan) { if let b = s.peek() { _ = b; s = o; s.advance(/* o */) } }
                    public func kept(_ s: inout Scan) { if let b = s.peek() { _ = b; let g = { s.advance(/* g */) }; g(); g() } }
                    """
            )
            #expect(split.findings == ["precondition precondition(offset < source.count)"])
            #expect(split.undecided == ["call s.advance(/* if */)", "call s.advance( )", "call s.advance(/* f */)", "call s.advance(/* o */)", "call s.advance(/* g */)"])
        }

        @Test func `what a call shows holds only where the call ran to its end`() throws {
            let places = try Self.places(
                """
                enum Refused: Error { case one }
                func checked(_ a: [Int], _ i: Int) throws -> Int { guard i >= 0, i < a.count else { throw Refused.one }; return 1 }
                struct Asked { func sure(_ a: [Int], _ i: Int) -> Int { precondition(i >= 0 && i < a.count); return 1 } }
                public func done(_ a: [Int], _ i: Int) throws -> Int { _ = try checked(a, i); return a[i] }
                public func dropped(_ a: [Int], _ i: Int) -> Int { _ = try? checked(a, i); return a[ i] }
                public func caught(_ a: [Int], _ i: Int) -> Int { do { _ = try checked(a, i) } catch {}; return a[i ] }
                public func left(_ a: [Int], _ i: Int) -> Int { do { _ = try checked(a, i) } catch { return 0 }; return a[i] }
                func chained(_ q: Asked?, _ a: [Int], _ i: Int) -> Int { _ = q?.sure(a, i); return a[ i ] }
                public func taken(_ a: [Int]) -> Int { var b = a; guard b.count > 1 else { return 0 }; let c = b.removeLast(); return c + b[1] }
                """
            )
            #expect(places.filter { $0.hasPrefix("index") } == ["index a[ i]", "index a[i ]", "index a[ i ]", "index b[1]"])
        }

        @Test func `a method that moves on when it returns, and one a subclass can override, show nothing of the state after`() throws {
            let places = try Self.places(
                """
                public struct Walk {
                    var at = 0
                    let all: [Int]
                    public init(_ all: [Int]) { self.all = all }
                    mutating func step() -> Bool { defer { at += 1 }; return at < all.count }
                    public mutating func next() -> Int { step() ? all[at] : 0 }
                }
                open class Guarded {
                    public init() {}
                    open func fits(_ a: [Int], _ i: Int) -> Bool { i >= 0 && i < a.count }
                    public final func sure(_ a: [Int], _ i: Int) -> Bool { i >= 0 && i < a.count }
                }
                public func open(_ g: Guarded, _ a: [Int], _ i: Int) -> Int { g.fits(a, i) ? a[ i] : 0 }
                public func final(_ g: Guarded, _ a: [Int], _ i: Int) -> Int { g.sure(a, i) ? a[i] : 0 }
                """
            )
            #expect(places == ["index all[at]", "index a[ i]"])
        }

        @Test func `a position that one of its own writes can take out of bounds stays a place`() throws {
            let back = Self.scanner.replacing("offset += 1 }", with: "offset += 1 }\n    public mutating func back() { offset -= 1 }")
            #expect(try Self.places(back).filter { $0.contains("[offset]") || $0.contains("UInt(offset)") } == ["index source[offset]", "conversion UInt(offset)"])
            let shorter = Self.scanner.replacing("let source", with: "var source").replacing("offset += 1 }", with: "offset += 1 }\n    public mutating func cut() { source = [] }")
            #expect(try Self.split(shorter).undecided == ["index source[offset]"])
            let open = Self.scanner.replacing("@usableFromInline var offset", with: "public var offset")
            #expect(try Self.split(open).undecided.contains("index source[offset]"))
            let elsewhere = Self.scanner + "func move(_ s: inout Scan, _ n: Int) { s.offset = n }"
            #expect(try Self.places(elsewhere).filter { $0.contains("[offset]") || $0.contains("UInt(offset)") } == ["index source[offset]", "conversion UInt(offset)"])
        }

        @Test func `an internal function is judged by the values its callers hand on, and not where a caller may be unseen`() throws {
            let places = try Self.places(
                """
                func seen(_ a: Int) -> UInt { UInt(a) }
                public func loop() { for i in 0..<8 { _ = seen(i) }; _ = seen(3) }
                func both(_ a: Int) -> Int8 { Int8(a) }
                public func small() { _ = both(3); _ = both(300) }
                func passed(_ a: Int) -> UInt { UInt( a) }
                public func map(_ x: [Int]) -> [UInt] { _ = passed(3); return x.map(passed) }
                package func shared(_ a: Int) -> UInt { UInt(a ) }
                public func share() { _ = shared(3) }
                struct Mark: Hashable { let n: Int; func hash(into h: inout Hasher) { h.combine(UInt(n)) } }
                """
            )
            #expect(places == ["conversion Int8(a)", "conversion UInt( a)", "conversion UInt(a )", "conversion UInt(n)"])
        }

        @Test func `a value followed through a conversion of ours is a finding where the caller hands it on`() throws {
            let split = try Self.split(
                """
                public struct Place { public let raw: UInt; public init(_ raw: UInt) { self.raw = raw } }
                extension Int { public init?(exactly p: Place) { guard p.raw <= UInt(Self.max) else { return nil }; self = Int(p.raw) } }
                public func at(_ a: [Int], _ p: Place) -> Int {
                    guard let index = Int(exactly: p) else { preconditionFailure() }
                    return a[index]
                }
                public func make(_ p: Place) -> [UInt] {
                    guard let n = Int(exactly: p) else { return [] }
                    return (0..<n).map { UInt($0) }
                }
                """
            )
            #expect(split.findings == ["precondition preconditionFailure()", "index a[index]"])
            #expect(split.undecided == [])
        }

        @Test func `a pointer step, a cast between words and a duration of 64 bits are no places, and what the library checks is`() throws {
            let split = try Self.split(
                """
                public func f(_ p: UnsafeMutablePointer<Int>, _ q: UnsafePointer<Int>, _ n: Int, _ s: Int64, _ w: Int128, _ a: [Int], _ r: Range<Int>) {
                    _ = p.advanced(by: n)
                    _ = p.move()
                    p.initialize(to: 1)
                    p.deinitialize(count: 1)
                    p.deinitialize(count: n)
                    p.update(from: q, count: 3)
                    _ = unsafeBitCast(n, to: UInt.self)
                    _ = Duration.seconds(s) + .nanoseconds(s)
                    _ = Duration.seconds(w)
                    _ = a.index(after: n)
                    _ = a.span.extracting(r)
                    _ = UnsafeMutablePointer<Int>.allocate(capacity: n)
                }
                public func g(_ a: Duration, _ b: Duration) -> Duration { a + b }
                """
            )
            #expect(
                split.findings == [
                    "precondition p.deinitialize(count: n)", "precondition p.update(from: q, count: 3)", "arithmetic Duration.seconds(w)",
                    "arithmetic a.index(after: n)", "index a.span.extracting(r)", "precondition UnsafeMutablePointer<Int>.allocate(capacity: n)",
                    "arithmetic a + b",
                ]
            )
            #expect(split.undecided == [])
        }

        @Test func `a value put in an output span is no place where the span is seen not to be full`() throws {
            let split = try Self.split(
                """
                public func f(_ output: inout OutputSpan<Int>, _ a: [Int]) {
                    var rest = a[...]
                    while !output.isFull, let one = rest.popFirst() { output.append(one) }
                    output.append(3)
                    if !output.isFull { output.append(4); output.append(5) }
                }
                """
            )
            #expect(split.findings + split.undecided == ["precondition output.append(3)", "precondition output.append(5)"])
        }

        @Test func `a range that contains a value bounds it, and a fixed array knows its size`() throws {
            let split = try Self.split(
                """
                public func f(_ n: Int, _ a: InlineArray<4, Int>) -> Int {
                    guard (0..<9).contains(n) else { fatalError() }
                    _ = UInt8(n)
                    _ = a[3]
                    _ = a[n & 3]
                    return a[n]
                }
                """
            )
            #expect(split.findings == ["fatal fatalError()"])
            #expect(split.undecided == ["index a[n]"])
        }

        static func across(_ low: Swift.String, _ user: Swift.String) throws -> (findings: [Swift.String], undecided: [Swift.String]) {
            let below = try Self.module(low, named: "low")
            let listing = Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: false, files: below.files), try Self.module("import low\n\(user)", over: low)])
            return (listing.places.map(\.code), listing.undecided.map(\.code))
        }

        @Test func `a divisor that a test shows is not zero divides, whichever way the test is written`() throws {
            let places = try Self.places(
                """
                public func unequal(_ a: Int) -> Int { if a != 0 { return 11 / a }; return 0 }
                public func other(_ a: Int) -> Int { if a == 0 { return 0 } else { return 12 % a } }
                public func early(_ a: Int) -> Int { guard a != 0 else { return 0 }; return 13 / a }
                public func both(_ a: Int) -> Bool { a != 0 && 14 / a > 1 }
                public func either(_ a: Int) -> Bool { a == 0 || 15 / a > 1 }
                public func negated(_ a: Int) -> Int { if !(a == 0) { return 16 / a }; return 0 }
                public func parts(_ a: Int) -> Int { a == 0 ? 0 : 17.quotientAndRemainder(dividingBy: a).quotient }
                public func steps(_ a: Int) { if a != 0 { for _ in stride(from: 0, to: 10, by: a) {} } }
                public func compound(_ a: Int) -> Int { var b = 18; if a != 0 { b /= a; b %= a }; return b }
                """
            )
            #expect(places == [])
        }

        @Test func `a divisor that is written after the test, or named again, may be zero`() throws {
            let places = try Self.places(
                """
                public func written(_ a: Int, _ c: Int) -> Int { var b = a; guard b != 0 else { return 0 }; b = c; return 11 / b }
                public func stepped(_ a: Int) -> Int { var b = a; guard b != 0 else { return 0 }; b &+= 1; return 12 / b }
                public func looped(_ a: Int) { var b = a; while b != 0 { b &-= 1; _ = 13 / b } }
                public func named(_ a: Int, _ c: Int) -> Int { guard a != 0 else { return 0 }; switch c { case let a: return 14 / a } }
                public func moved(_ a: Int, _ c: Int) -> Int { var b = a; guard c &- b != 0 else { return 0 }; b = c; return 15 / (c &- b) }
                public func untrue(_ a: Int) -> Int { if a != 0 { return 1 }; return 16 / a }
                public func unsure(_ a: Int, _ c: Bool) -> Int { if a != 0 || c { return 17 / a }; return 0 }
                public func one(_ a: Int) -> Int { a != 1 ? 18 / a : 0 }
                """
            )
            #expect(places == ["11 / b", "12 / b", "13 / b", "14 / a", "15 / (c &- b)", "16 / a", "17 / a", "18 / a"].map { "arithmetic \($0)" })
        }

        @Test func `the smallest value divided by -1 stays a place where the divisor is not zero`() throws {
            let listing = try Fleet.Trap.Listing.of([
                Self.module(
                    """
                    public func f(_ x: Int, _ a: Int) -> Int { a != 0 ? x / a : 0 }
                    public func g(_ x: Int, _ a: Int) -> Int { a != 0 ? x.quotientAndRemainder(dividingBy: a).quotient : 0 }
                    public func h(_ x: Int, _ a: Int) -> Int { a != 0 && a != -1 ? x / a : 0 }
                    public func i(_ x: Int, _ a: Int) -> Int { a != 0 && x > 0 ? x % a : 0 }
                    public func j(_ x: Int, _ a: Int) -> Int { x / a }
                    """
                )
            ])
            #expect(listing.undecided.map(\.code) == [])
            #expect(listing.places.map { "\($0.line) \($0.reason)" } == ["1 the result may not fit", "2 the result may not fit", "5 the divisor may be zero"])
        }

        @Test func `what a division by a value that is not zero gives is known`() throws {
            let places = try Self.places(
                """
                public func f(_ x: Int8, _ a: Int8) -> Int8 { a != 0 && x > 0 ? x / a + 1 : 0 }
                public func g(_ x: Int8, _ a: Int8) -> Int8 { a != 0 && x > 0 && x < 100 ? x / a + 1 : 0 }
                """
            )
            #expect(places == ["arithmetic x / a + 1"])
        }

        @Test func `a call that reaches a division through many others is a finding only where the caller hands over the divisor`() throws {
            let steps = (1...20).map { "public func step\($0)(_ a: Int, _ b: Int) -> Int { step\($0 - 1)(a, b) }" }
            let low = """
                public func split<Value: BinaryInteger>(_ a: Value, by b: Value) -> Value { a.quotientAndRemainder(dividingBy: b).quotient }
                public func step0(_ a: Int, _ b: Int) -> Int { split(a, by: b) }
                \(steps.joined(separator: "\n"))
                public func days(_ a: Int) -> Int { step20(a, 86400) }
                """
            let user = """
                public func f(_ b: Int) -> Int { step20(100, b) }
                public func g(_ a: [Int]) -> Int { days(a.reduce(0, &+)) }
                """
            let listed = try Self.across(low, user)
            #expect(listed.findings == ["step20(100, b)"])
            #expect(listed.undecided == [])
        }

        static let calendar = """
            public struct Moment {
                public let seconds: Int
                public init(raw seconds: Int) { self.seconds = seconds }
                public init(_ seconds: some BinaryInteger) { self.init(raw: Int(seconds)) }
                public func adding(_ more: some BinaryInteger) -> Moment { Moment(seconds + Int(more)) }
            }
            public struct Stamp {
                public let moment: Moment
                init(kept moment: Moment) { self.moment = moment }
                public init?(_ moment: Moment) {
                    guard (0..<9999).contains(moment.seconds) else { return nil }
                    self.init(kept: moment)
                }
                public init?(after moment: Moment) {
                    guard Stamp(moment) != nil else { return nil }
                    self.init(kept: Moment(moment.seconds + 1))
                }
                public var text: String { Moment(Int(moment.seconds) - 1).seconds.description }
            }

            """

        @Test func `a date of four parsed digits handed to another package is no finding, and a free one is`() throws {
            let split = try Self.across(
                Self.calendar + "public func digits(_ a: ArraySlice<UInt8>) -> Int { a.prefix(4).reduce(0) { $0 &* 10 &+ Int($1) } }",
                """
                public func parsed(_ a: ArraySlice<UInt8>) -> Stamp? { let moment = Moment(digits(a)); return Stamp(after: moment) }
                public func added(_ m: Moment, _ n: Int) -> Moment { m.adding(n) }
                """
            )
            #expect(split.findings == ["m.adding(n)"])
            #expect(!split.undecided.contains("Moment(digits(a))"))
        }

        @Test func `a value whose every public initializer bounds it is no finding where another package writes it`() throws {
            let split = try Self.across(
                Self.calendar,
                """
                public enum Value { case stamp(Stamp), plain(Int) }
                public func write(_ v: Value) -> String {
                    switch v {
                    case .stamp(let stamp): stamp.text
                    case .plain(let n): n.description
                    }
                }
                """
            )
            #expect(split.findings == [])
        }

        @Test func `one second more on a moment the function made is no finding, and on any moment it is`() throws {
            let split = try Self.across(
                Self.calendar,
                """
                public func leap(_ a: [Int]) -> Moment { let made = Moment(a.reduce(0, &+)); return made.adding(1) }
                public func any(_ m: Moment) -> Moment { m.adding(1) }
                """
            )
            #expect(split.findings == ["m.adding(1)"])
            #expect(split.undecided == ["made.adding(1)"])
        }

        @Test func `an index the collection's indices contain is no place, here and for a call from another package, and one tested otherwise is`() throws {
            let low = """
                extension Collection {
                    public func element(at index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
                    public func other(at index: Index, _ last: Index) -> Element? { indices.contains(last) ? self[index] : nil }
                    public func outside(at index: Index) -> Element? { indices.contains(index) ? nil : self[index] }
                }
                public func at(_ a: [Int], _ i: Int) -> Int? { guard a.indices.contains(i) else { return nil }; return a[i] }
                public func part(_ a: ArraySlice<Int>, _ i: Int) -> Int? { a.indices.contains(i) ? a[i] : nil }
                public func moved(_ a: [Int], _ i: Int) -> Int? { var i = i; guard a.indices.contains(i) else { return nil }; i += 5; return a[i] }
                public func beside(_ a: [Int], _ b: [Int], _ i: Int) -> Int? { b.indices.contains(i) ? a[i] : nil }
                """
            #expect(try Self.places(low).filter { $0.hasPrefix("index") } == ["index a[i]", "index a[i]"])
            let split = try Self.across(
                low,
                """
                public func f(_ a: [Int], _ i: Int) -> Int? { a.element(at: i &- 1) }
                public func g(_ a: [Int]) -> Int? { a.element(at: -1) }
                public func h(_ s: String, _ i: String.Index) -> Character? { s.element(at: i) }
                public func k(_ a: [Int]) -> Int? { a.outside(at: -1) }
                """
            )
            #expect(split.findings == [])
            #expect(split.undecided == ["a.outside(at: -1)"])
        }

        @Test func `a body whose first generic self stands deep inside others is read once for each node`() throws {
            let own = #"{"_kind":"declref_expr","type":"$sxD","decl":{"base_name":"self","decl_usr":""}}"#
            let deep = (0..<60).reduce(own) { inner, _ in "{\"_kind\":\"paren_expr\",\"type\":\"$sytD\",\"sub_expr\":\(inner)}" }
            #expect(Fleet.Trap.Source.own(try Fleet.Trap.Node.read(deep)) == "x")
        }

        @Test func `the seconds of a duration are a place unless they are seen to fit`() throws {
            let split = try Self.split(
                """
                public func f(_ d: Duration) -> Int64 { d.components.seconds }
                public func g(_ n: Int32) -> Int64 { Duration.seconds(n).components.seconds }
                public func h(_ d: Duration) -> Int64 { d < .seconds(5) && d > .zero ? d.components.seconds : 0 }
                public func k(_ d: Duration) -> Double { d / Duration.zero }
                public func m(_ a: [Duration]) -> Int64 { a.reduce(.zero) { Swift.max($0, $1) }.components.seconds }
                """
            )
            #expect(split.findings == ["conversion d.components"])
            #expect(split.undecided == ["conversion a.reduce(.zero) { Swift.max($0, $1) }.components"])
        }

        @Test func `the seconds between two moments read from now and of a constant fit, and of any other duration are a place`() throws {
            let split = try Self.split(
                """
                public enum Limits {
                    public static let tests: Duration = .seconds(30 * 60)
                    public static var open: Duration = .seconds(1)
                }
                public struct Watch {
                    private let started: ContinuousClock.Instant
                    private var last: SuspendingClock.Instant = SuspendingClock.now
                    private var given: ContinuousClock.Instant
                    public init(_ moment: ContinuousClock.Instant) {
                        started = ContinuousClock.now
                        given = moment
                    }
                    public mutating func mark() { last = SuspendingClock.now }
                    public func stored() -> Int64 { (ContinuousClock.now - started).components.seconds }
                    public func again() -> Int64 { last.duration(to: SuspendingClock.now).components.seconds }
                    public func taken() -> Int64 { (ContinuousClock.now - given).components.seconds }
                }
                public func local() -> Int64 {
                    let started = ContinuousClock.now
                    let elapsed = ContinuousClock.now - started
                    return elapsed.components.seconds
                }
                public func named(_ s: SuspendingClock) -> Int64 {
                    let started = s.now
                    return started.duration(to: s.now).components.seconds
                }
                public func since(_ a: ContinuousClock.Instant) -> Int64 { (ContinuousClock.now - a).components.seconds }
                public func until(_ a: SuspendingClock.Instant) -> Int64 { SuspendingClock.now.duration(to: a).components.seconds }
                public func constant() -> Int64 { Limits.tests.components.seconds }
                public func variable() -> Int64 { Limits.open.components.seconds }
                """
            )
            #expect(
                split.findings + split.undecided == [
                    "conversion (ContinuousClock.now - given).components", "conversion (ContinuousClock.now - a).components", "conversion SuspendingClock.now.duration(to: a).components",
                    "conversion Limits.open.components",
                ]
            )
        }

        @Test func `a wait for a time seen to be short is no place, and for any other it is`() throws {
            let places = try Self.places(
                """
                public func f(_ c: ContinuousClock, _ s: SuspendingClock, _ d: Duration) async throws {
                    for n in 1...5 { try await c.sleep(for: .seconds(n * 2)) }
                    try await s.sleep(for: .milliseconds(20), tolerance: .milliseconds(1))
                    try await c.sleep(until: c.now + .seconds(3), tolerance: nil)
                    let end = s.now.advanced(by: .seconds(3))
                    try await s.sleep(until: end, tolerance: nil)
                    try await Task.sleep(for: .seconds(1))
                    try await Task.sleep(until: .now + .seconds(1), clock: .continuous)
                    try await c.sleep(for: d)
                    try await s.sleep(for: .seconds(1), tolerance: d)
                    try await c.sleep(until: c.now + d, tolerance: nil)
                    try await s.sleep(until: s.now.advanced(by: d), tolerance: nil)
                    try await Task.sleep(for: d)
                    try await Task.sleep(until: .now + d, clock: .continuous)
                    try await Task.sleep(for: .seconds(1 << 40))
                }
                public func g(_ c: some Clock<Duration>, _ d: Duration) async throws {
                    try await c.sleep(for: .seconds(2))
                    try await c.sleep(for: d)
                }
                """
            )
            #expect(
                places.filter { $0.contains("sleep") } == [
                    "unseen c.sleep(for: d)", "unseen s.sleep(for: .seconds(1), tolerance: d)", "unseen c.sleep(until: c.now + d, tolerance: nil)",
                    "unseen s.sleep(until: s.now.advanced(by: d), tolerance: nil)", "unseen Task.sleep(for: d)",
                    "unseen Task.sleep(until: .now + d, clock: .continuous)", "unseen Task.sleep(for: .seconds(1 << 40))", "unseen c.sleep(for: d)",
                ]
            )
        }

        @Test func `a default argument is a value of the callee's own, and a call that names it is judged by what it names`() throws {
            let split = try Self.across(
                """
                public func wait(_ a: [Int], delay: Duration = .milliseconds(250), tries: Int = 3) -> Duration { precondition(tries > 0); return delay * tries }
                public func twice(_ delay: Duration = .milliseconds(250)) -> Duration { delay + .seconds(1) }
                """,
                """
                public func quiet(_ a: [Int]) { _ = wait(a, delay: .seconds(1)); _ = twice(); _ = wait(a) }
                public func named(_ a: [Int], _ n: Int, _ d: Duration) { _ = wait(a, delay: .seconds(1), tries: n); _ = wait(a, tries: 0); _ = twice(d) }
                """
            )
            #expect(split.findings == ["wait(a, delay: .seconds(1), tries: n)", "wait(a, tries: 0)", "twice(d)"])
            #expect(split.undecided == [])
        }

        @Test func `a call into another package is judged by the constants, the bounds and the types handed over`() throws {
            let split = try Self.across(
                """
                public func byte(_ v: some BinaryInteger) -> UInt8 { UInt8(v) }
                public func deep(_ v: some BinaryInteger) -> UInt8 { byte(v) }
                public func sum<T: Numeric>(_ a: T, _ b: T) -> T { a + b }
                public func at(_ a: [Int], _ i: Int) -> Int { a[i] }
                public func power(_ n: Int) -> Int { precondition(n > 0 && (n & (n - 1)) == 0); return n }
                public func loop(_ n: Int, _ x: Bool) -> Int { x ? loop(n, !x) : at([1], n) }
                """,
                """
                public func fixed(_ u: UInt8) { _ = byte(200); _ = byte(300); _ = byte(u); _ = deep(u); _ = sum(1, 2); _ = power(4); _ = power(3) }
                public func bounded(_ a: [Int], _ n: Int) { if n >= 0, n < 200 { _ = deep(n + 1) }; if n >= 0, n < a.count { _ = at(a, n) } }
                public func free(_ n: Int) { _ = deep(n) }
                public func more(_ n: Int) { _ = sum(n, 2) }
                public func inside(_ a: [Int], _ n: Int) { _ = at(a, n) }
                public func round(_ n: Int) { _ = loop(n, true) }
                """
            )
            #expect(split.findings == ["byte(300)", "power(3)", "deep(n)", "sum(n, 2)", "at(a, n)", "loop(n, true)"])
            #expect(split.undecided == [])
        }

        @Test func `a bound the caller tested does not outlive a change, a shadow or a closure's own parameter in the callee`() throws {
            let split = try Self.across(
                """
                public func step(_ a: [Int], _ i: inout Int) -> Int { i += 5; return a[i] }
                public func later(_ a: [Int], _ i: Int) -> Int { var i = i; i += 1; return a[i] }
                public func each(_ a: [Int], _ i: Int) -> Int { a.reduce(0) { _, i in a[i] } }
                public func other(_ a: [Int], _ i: Int, _ b: [Int]) -> Int { let a = b; return a[i] }
                public func mixed(_ i: Int, _ a: [Int], _ b: [Int]) -> Int { a[i] &+ b[i] }
                public func again(_ a: [Int], _ i: Int) -> Int { i == 0 ? a[0] : again(a, i - 1) &+ a[i + 1] }
                public func same(_ a: [Int], _ i: Int) -> Int { a[i] }
                """,
                """
                public func f(_ a: [Int], _ b: [Int], _ i: Int) {
                    guard i >= 0, i < a.count else { return }
                    _ = same(a, i)
                    _ = later(a, i)
                    _ = each(a, i)
                    _ = other(a, i, b)
                    _ = mixed(i, a, b)
                    _ = mixed(i, a, a)
                    _ = again(a, i)
                    var j = i
                    _ = step(a, &j)
                    _ = same(a, j)
                }
                """
            )
            #expect((split.findings + split.undecided).sorted() == ["again(a, i)", "each(a, i)", "later(a, i)", "mixed(i, a, b)", "other(a, i, b)", "same(a, j)", "step(a, &j)"])
        }

        @Test func `a parameter of a closure or an inner function has none of the bounds of a value of the same name`() throws {
            let places = try Self.places(
                """
                public func f(_ a: [Int], _ i: Int, _ b: [Int]) {
                    guard i >= 0, i < a.count else { return }
                    _ = a[i]
                    _ = b.map { i in a[i ] }
                    func inner(_ i: Int) -> Int { a[ i] }
                    let kept = { (i: Int) in a[ i ] }
                    _ = inner(9) &+ kept(9)
                }
                public func g(_ s: String) -> Substring? { let mark = s.firstIndex(of: "?"); return mark.map { at in s[s.index(after: at)...] } }
                """
            )
            #expect(places == ["index a[i ]", "index a[ i]", "index a[ i ]"])
        }

        @Test func `a call a conformance of the type handed over can trap in is not called safe`() throws {
            let split = try Self.across(
                "public protocol Place { func at(_ i: Int) -> Int }\npublic func first<P: Place>(_ p: P) -> Int { p.at(3) }",
                """
                public struct Row: Place { let a: [Int]; public init(_ a: [Int]) { self.a = a }; public func at(_ i: Int) -> Int { a[i] } }
                public struct Flat: Place { public init() {}; public func at(_ i: Int) -> Int { i } }
                public func f(_ a: [Int]) { _ = first(Row(a)); _ = first(Flat()) }
                """
            )
            #expect(split.findings == ["a[i]"])
        }

        @Test func `a capacity handed on through a conversion of another package reaches the precondition`() throws {
            let split = try Self.across(
                """
                public struct Count { public let raw: UInt; public init(_ raw: UInt) { self.raw = raw } }
                extension Int { public init(bits c: Count) { self = Int(bitPattern: c.raw) } }
                """,
                """
                final class Ring { init(capacity: Int) { precondition(capacity > 0 && (capacity & (capacity - 1)) == 0) } }
                public struct Queue { let ring: Ring; public init(capacity: Count) { ring = Ring(capacity: Int(bits: capacity)) } }
                """
            )
            #expect(split.findings == ["precondition(capacity > 0 && (capacity & (capacity - 1)) == 0)", "Ring(capacity: Int(bits: capacity))"])
            #expect(split.undecided == [])
        }

        @Test(arguments: [
            ("OutputSpan<Int>", "withUnsafeMutableBufferPointer", "UnsafeMutableBufferPointer<Int>"),
            ("OutputRawSpan", "withUnsafeMutableBytes", "UnsafeMutableRawBufferPointer"),
        ])
        func `a count the library checks when a closure returns is a place where it is written`(_ span: Swift.String, _ name: Swift.String, _ buffer: Swift.String) throws {
            let split = try Self.split(
                """
                public func edit(_ o: inout \(span), _ body: (\(buffer), inout Int) throws -> Void) rethrows {
                    var (all, count) = o.\(name) { all, count in (all, count) }
                    defer {
                        let final = count
                        o.\(name) { _, kept in kept = final }
                    }
                    try body(all, &count)
                }
                public func good(_ o: inout \(span), _ n: Int) {
                    o.\(name) { _, kept in kept = 0 }
                    o.\(name) { b, kept in kept = b.count }
                    o.\(name) { b, kept in if n >= 0, n <= b.count { kept = n } }
                    o.\(name) { b, kept in if kept < b.count { kept += 1 } }
                }
                public func bad(_ o: inout \(span), _ n: Int, _ body: (inout Int) -> Void) {
                    o.\(name) { _, kept in kept = n }
                    o.\(name) { _, kept in kept += 1 }
                    o.\(name) { _, kept in body(&kept) }
                }
                public func whole(_ o: inout \(span), _ body: (\(buffer), inout Int) -> Void) { o.\(name)(body) }
                """
            )
            #expect(split.findings == ["precondition kept = final", "precondition kept = n", "precondition body(&kept)", "precondition o.\(name)(body)"])
            #expect(split.undecided == ["precondition kept += 1"])
        }

        @Test func `a buffer a closure must keep, and a fixed array a closure must fill, are places`() throws {
            let split = try Self.split(
                """
                public func f(_ a: inout [Int], _ body: (inout UnsafeMutableBufferPointer<Int>) -> Void, _ fill: (inout OutputSpan<Int>) -> Void) {
                    a.withUnsafeMutableBufferPointer { b in b.sort(); if !b.isEmpty { b[0] = 1 } }
                    a.withUnsafeMutableBufferPointer { b in b = .init(start: nil, count: 0) }
                    a.withUnsafeMutableBufferPointer { b in body(&b) }
                    a.withUnsafeMutableBufferPointer(body)
                    _ = InlineArray<3, Int>(initializingWith: fill)
                    _ = InlineArray<3, Int>(initializingWith: { $0.append(1) })
                }
                """
            )
            #expect(
                split.findings.filter { $0.hasPrefix("precondition") } == [
                    "precondition body(&b)", "precondition a.withUnsafeMutableBufferPointer(body)", "precondition InlineArray<3, Int>(initializingWith: fill)",
                ]
            )
            #expect(split.undecided.contains("precondition b = .init(start: nil, count: 0)"))
            #expect(split.undecided.contains("precondition InlineArray<3, Int>(initializingWith: { $0.append(1) })"))
        }

        static func agreed(_ place: Source::Source.Identity, _ claim: Fleet.Reason.Claim) throws -> [Fleet.Reason] {
            [.init(place: place, claim: claim, text: "a is bounded", writer: try #require(.init(1)))]
        }

        @Test func `a recorded reason ends when the code under the place changes`() throws {
            let source = "public func f(_ a: Int) -> Int { a + 1 }"
            let listing = try Fleet.Trap.Listing.of([Self.module(source)])
            let place = try #require(listing.places.first?.place)
            let reasons = try Self.agreed(place, .safe)
            #expect(try Self.places(source, reasons: reasons) == [])
            #expect(try Self.places("public func f(_ a: Int) -> Int { _ = a; return a + 1 }", reasons: reasons) == ["arithmetic a + 1"])
        }

        @Test func `a precondition a reason records reaches the callers, and the reason ends when the callee changes`() throws {
            let source = "func low(_ a: [Int]) -> Int { a[0] }\npublic func f(_ a: [Int]) -> Int { low(a) }"
            let place = try #require(try Fleet.Trap.Listing.of([Self.module(source)]).places.first?.place)
            let reasons = try Self.agreed(place, .precondition)
            #expect(try Self.places(source, reasons: reasons) == ["index a[0]", "call low(a)"])
        }

        static let chain = (
            low: "public func low(_ a: [Int]) -> Int { a[0] }\npublic func calm(_ a: Int) -> Int { a }\npublic func both(_ a: [Int]) -> Int { calm(low(a)) }",
            user: "public func f(_ a: [Int]) -> Int { both(a) }"
        )

        static func stacked(_ low: Swift.String, _ user: Swift.String, reasons: [Swift.String: [Fleet.Reason]] = [:]) throws -> Fleet.Trap.Listing {
            let below = try Self.module(low, named: "low")
            return Fleet.Trap.Listing.of(
                [.init(name: "low", package: "low", own: false, files: below.files), try Self.module("import low\n\(user)", over: low)],
                reasons: reasons
            )
        }

        static func lowest(_ low: Swift.String) throws -> Source::Source.Identity {
            let below = try Self.module(low, named: "low")
            return try #require(Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: true, files: below.files)]).places.first?.place)
        }

        @Test func `a call names the place below where the trap is written`() throws {
            let call = try #require(try Self.stacked(Self.chain.low, Self.chain.user).places.first)
            #expect(call.code == "both(a)")
            let place = try Self.lowest(Self.chain.low)
            #expect(call.causes == [.init(package: "low", file: "t.swift", line: 1, column: 38, place: place)])
        }

        @Test func `an undecided call names the place below`() throws {
            let listing = try Self.stacked(
                "public struct Low { var all: [Int] = []; public init() {}; public func first() -> Int { all[0] } }",
                "public func f() -> Int { Low().first() }"
            )
            #expect(listing.undecided.map(\.code) == ["Low().first()"])
            #expect(listing.undecided.first?.causes.map(\.place.name) == ["t.swift first index"])
        }

        @Test func `a reason of a package below that counts as safe takes the calls that reach it off every list`() throws {
            let place = try Self.lowest(Self.chain.low)
            let listing = try Self.stacked(Self.chain.low, Self.chain.user, reasons: ["low": Self.agreed(place, .safe)])
            #expect(listing.all.isEmpty)
            #expect(listing.below == 1)
        }

        @Test func `a reason that counts as safe takes the calls in its own package off the list too`() throws {
            let source = "func low(_ a: [Int]) -> Int { precondition(a.count > 3); return 1 }\npublic func f(_ a: [Int]) -> Int { low(a) }"
            let place = try #require(try Fleet.Trap.Listing.of([Self.module(source)]).places.first { $0.kind == .precondition }?.place)
            #expect(try Self.places(source).contains("call low(a)"))
            let listing = try Fleet.Trap.Listing.of([Self.module(source)], reasons: ["t": Self.agreed(place, .safe)])
            #expect(listing.places + listing.undecided + listing.stated == [])
            #expect(listing.harmless.map(\.code) == ["precondition(a.count > 3)"])
        }

        @Test func `a crash below without a reason that counts is still listed in the caller`() throws {
            let low =
                "public func low(_ a: [Int]) -> Int { a[0] }\npublic func more(_ a: [Int]) -> Int { precondition(a.count > 3); return 1 }\npublic func both(_ a: [Int]) -> Int { more(a) &+ low(a) }"
            let place = try Self.lowest(low)
            for claim in [Fleet.Reason.Claim.safe, .precondition] {
                let listing = try Self.stacked(low, Self.chain.user, reasons: ["low": Self.agreed(place, claim)])
                #expect(listing.places.map(\.code) == ["both(a)"])
            }
        }

        @Test func `a reason of a package below whose code changed takes no call off the list`() throws {
            let place = try Self.lowest(Self.chain.low)
            let changed = Self.chain.low.replacing("a[0]", with: "a[1]")
            #expect(try Self.stacked(changed, Self.chain.user, reasons: ["low": Self.agreed(place, .safe)]).places.map(\.code) == ["both(a)"])
            #expect(try Self.stacked(Self.chain.low, Self.chain.user, reasons: ["other": Self.agreed(place, .safe)]).places.map(\.code) == ["both(a)"])
        }

        @Test func `a place with a counting precondition is stated, and a caller still carries it`() throws {
            let place = try Self.lowest(Self.chain.low)
            let reasons = try Self.agreed(place, .precondition)
            let below = try Self.module(Self.chain.low, named: "low")
            let alone = Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: true, files: below.files)], reasons: ["low": reasons])
            #expect(alone.stated.map(\.code) == ["a[0]"])
            #expect(alone.places.map(\.code) == ["low(a)"])
            #expect(try Self.stacked(Self.chain.low, Self.chain.user, reasons: ["low": reasons]).places.map(\.code) == ["both(a)"])
        }

        @Test func `a call that is shown to keep a stated condition of a package below is no place`() throws {
            let low = "public func low(_ n: Int) -> Int { precondition(n > 3); return n }"
            let reasons = ["low": try Self.agreed(try Self.lowest(low), .precondition)]
            let listing = try Self.stacked(low, "public func f(_ n: Int) -> Int { low(4) &+ low( n) }", reasons: reasons)
            #expect(listing.all.map(\.code) == ["low( n)"])
            #expect(listing.below == 1)
        }

        @Test func `a reason for a call that comes back to itself counts, however many reasons stand beside it`() throws {
            let source = """
                public protocol Words { func at(_ i: Int) -> Int }
                public struct Plain: Words { let a: [Int]; public func at(_ i: Int) -> Int { a[i] } }
                public struct Over<Base: Words>: Words { let base: Base; public func at(_ i: Int) -> Int { base.at(i &+ 1) } }
                public struct Late<Base: Words>: Words { let base: Base; public func at(_ i: Int) -> Int { base.at(i &+ 2) } }
                """
            let reasons = try ["base.at(i &+ 1)", "base.at(i &+ 2)"].map { try Self.safe(source, $0) }
            for some in [reasons[0], reasons[1], reasons[0] + reasons[1]] {
                let listing = try Self.own(source, reasons: some)
                #expect(listing.harmless.map(\.place) == some.map(\.place))
                #expect(Fleet.Reason.Judged(some, at: Swift.Set(listing.all.map(\.place))).refused.isEmpty)
            }
        }

        @Test func `the digest of a call in a loop does not rest on the other reasons in the loop, so all of them count together`() throws {
            let source = """
                public protocol Words { func at(_ i: Int) -> Int }
                public struct Plain: Words { let a: [Int]; public func at(_ i: Int) -> Int { a[i] } }
                public struct Over<Base: Words>: Words { let base: Base; public func at(_ i: Int) -> Int { base.at(i &+ 1) } }
                public struct Late<Base: Words>: Words { let base: Base; public func at(_ i: Int) -> Int { base.at(i &+ 2) } }
                """
            let calls = try ["base.at(i &+ 1)", "base.at(i &+ 2)"].map { try Self.safe(source, $0) }
            for some in [calls[0], calls[1], calls[0] + calls[1]] {
                let listing = try Self.own(source, reasons: some)
                #expect(Swift.Set(listing.harmless.map(\.place)) == Swift.Set(some.map(\.place)))
                let listed = Swift.Set(listing.all.map(\.place))
                #expect(calls.joined().allSatisfy { listed.contains($0.place) })
            }
            let changed = source.replacing("i &+ 2", with: "i &+ 3")
            #expect(try Self.own(changed, reasons: calls[0]).harmless.isEmpty)
        }

        @Test func `a call of a subscript reaches only the witnesses with its labels`() throws {
            let places = try Self.places(
                """
                public protocol Words { subscript(word i: Int) -> Int { get }; subscript(bit i: Int) -> Int { get } }
                extension Words { public subscript(word i: Int) -> Int { i } }
                public struct Plain: Words { let cells: [Int]; public subscript(bit i: Int) -> Int { cells[i] } }
                public func word(_ w: some Words, _ i: Int) -> Int { w[word: i &+ 1] }
                public func bit(_ w: some Words, _ i: Int) -> Int { w[bit: i &+ 1] }
                public func plain(_ w: Plain, _ i: Int) -> Int { w[word: i &+ 1] }
                """
            )
            #expect(places == ["index cells[i]", "call w[bit: i &+ 1]"])
        }

        @Test func `a clamped unsigned value is not negative, and a range up to the larger of its start and another does not cross`() throws {
            let places = try Self.places(
                """
                func size(_ n: UInt) -> Int { Int(clamping: n) }
                public func a(_ n: UInt) -> [Int] { Array(repeating: 0, count: size(n)) }
                public func b(_ n: Int64) -> [Int] { Array(repeating: 0, count: Int(clamping: n)) }
                public func c(_ low: Int, _ high: Int) -> Range<Int> { low..<max(low, high) }
                public func d(_ low: Int, _ high: Int) -> Range<Int> { low..<max(1, high) }
                """
            )
            #expect(places == ["precondition Array(repeating: 0, count: Int(clamping: n))", "range low..<max(1, high)"])
        }

        @Test func `the digest of a call stays when only a harmless part below changed, and ends when a part that can trap did`() throws {
            func digest(_ low: Swift.String, _ reasons: [Fleet.Reason] = []) throws -> Source::Source.Identity.Digest? {
                try Self.stacked(low, Self.chain.user, reasons: ["low": reasons]).places.first?.place.digest
            }
            let first = try #require(try digest(Self.chain.low))
            #expect(try digest(Self.chain.low.replacing("-> Int { a }", with: "-> Int { a &+ 1 }")) == first)
            #expect(try digest(Self.chain.low.replacing("-> Int { a }", with: "-> Int { a + 1 }")) != first)
            #expect(try digest(Self.chain.low.replacing("a[0]", with: "a[1]")) != first)
        }

        @Test func `the digest of a call stays when a place below with a reason of its own is changed and gets a new reason`() throws {
            let low =
                "public func low(_ a: [Int]) -> Int { a[0] }\npublic func more(_ a: [Int]) -> Int { precondition(a.count > 3); return 1 }\npublic func both(_ a: [Int]) -> Int { more(a) &+ low(a) }"
            let changed = low.replacing("a[0]", with: "a[2]")
            func digest(_ low: Swift.String) throws -> Source::Source.Identity.Digest? {
                try Self.stacked(low, Self.chain.user, reasons: ["low": Self.agreed(try Self.lowest(low), .safe)]).places.first?.place.digest
            }
            let first = try #require(try digest(low))
            #expect(try digest(changed) == first)
        }

        @Test func `the digest of a place is the same in its own package and in one above it that also holds other conformances`() throws {
            let low =
                "public protocol Row { func at(_ i: Int) -> Int }\npublic func first(_ r: some Row, _ i: Int) -> Int { r.at(i &+ 1) &+ r.at(3) }\npublic struct Low: Row { let a: [Int]; public func at(_ i: Int) -> Int { a[i] } }"
            let below = try Self.module(low, named: "low")
            let beside = try Self.module("import low\npublic struct Loud: Row { let a: [Int]; public func at(_ i: Int) -> Int { a[i &+ 1] } }", over: low, named: "beside")
            let user = try Self.module("import low\npublic func f(_ a: Low) -> Int { first(a, 4) }", over: low)
            let listed = Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: true, files: below.files)])
            let reasons = try (listed.places + listed.undecided).filter { $0.kind == .call }.flatMap { try Self.agreed($0.place, .safe) }
            #expect(reasons.count == 2)
            let listing = Fleet.Trap.Listing.of(
                [
                    .init(name: "low", package: "low", own: false, files: below.files), .init(name: "beside", package: "beside", own: false, files: beside.files),
                    user,
                ],
                reasons: ["low": reasons]
            )
            #expect(listing.below == 2)
        }

        static func below(_ source: Swift.String, reasons: [Fleet.Reason]) throws -> Swift.Int {
            let low = try Self.module(source, named: "low")
            let user = try Self.module("import low\npublic func user() {}", over: source)
            return Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: false, files: low.files), user], reasons: ["low": reasons]).below
        }

        @Test func `the digest of a place is the same without a type of the same name inside a type it does not name, as a trait turned off leaves it`() throws {
            let source = "public func at(_ all: [Int], _ i: Int) -> Int { typealias Key = Int; return all[Key(i)] }"
            let beside = "\npublic struct Box<Base> {}\nextension Box { public typealias Key = Base }"
            let reasons = try Self.safe(source + beside, "all[Key(i)]")
            #expect(try Self.safe(source, "all[Key(i)]").map(\.place) == reasons.map(\.place))
            #expect(try Self.below(source, reasons: reasons) == 1)
            #expect(try Self.below(source.replacing("all[Key(i)]", with: "all[Key(i) &+ 1]"), reasons: reasons) == 0)
        }

        @Test func `a reason ends when a type inside a protocol or a class above the one it names changes`() throws {
            let use = "public func at(_ key: Key) -> Int { Cells.wide[Int(key)] }"
            let one = "\(Self.cells)public protocol Keyed {}\nextension Keyed { public typealias Key = UInt8 }\npublic struct Box: Keyed {}\nextension Box { \(use) }"
            #expect(try !Self.stands(one, "Cells.wide[Int(key)]", "Key = UInt8", "Key = UInt16"))
            let two = "\(Self.cells)open class Low { public typealias Key = UInt8 }\npublic class Mid: Low {}\npublic final class Box: Mid { \(use) }"
            #expect(try !Self.stands(two, "Cells.wide[Int(key)]", "Key = UInt8", "Key = UInt16"))
        }

        @Test func `the type a conformance names for a generic place is part of what its reason rests on`() throws {
            let source = """
                public protocol Few { associatedtype Key: FixedWidthInteger; var key: Key { get } }
                public struct Low: Few { public typealias Key = UInt8; public var key: Key { 1 } }
                \(Self.cells)public func at<K: Few>(_ few: K) -> Int { Cells.wide[Int(few.key)] }
                """
            #expect(try !Self.stands(source, "Cells.wide[Int(few.key)]", "Key = UInt8", "Key = UInt16"))
        }

        @Test func `a conformance a trait leaves out changes no first part, and ends the reason in the package itself`() throws {
            let low =
                "public protocol Row { func at(_ i: Int) -> Int }\npublic func first(_ r: some Row, _ i: Int) -> Int { r.at(i &+ 1) }\npublic struct Low: Row { let a: [Int]; public func at(_ i: Int) -> Int { a[i] } }"
            let more = "\npublic struct Loud: Row { let a: [Int]; public func at(_ i: Int) -> Int { a[i &+ 1] } }"
            let reasons = try Self.safe(low + more, "r.at(i &+ 1)")
            #expect(try Self.below(low + more, reasons: reasons) == 1)
            #expect(try Self.below(low, reasons: reasons) == 1)
            #expect(try Self.own(low + more, reasons: reasons).harmless.map(\.code) == ["r.at(i &+ 1)"])
            #expect(try Self.own(low + more.replacing("i &+ 1] ", with: "i &+ 2] "), reasons: reasons).harmless.isEmpty)
        }

        @Test func `a member asked of a generic value rests on the types that can stand there, and one asked of a named type on that type alone`() throws {
            let types =
                "public protocol Sized { static var limit: Int { get } }\npublic protocol Few: Sized {}\npublic struct Small: Few { public static var limit: Int { 3 } }\npublic struct Large: Sized { public static var limit: Int { 9 } }\n"
            let source = "\(Self.cells)\(types)public func at<S: Few>(_ s: S.Type) -> Int { Cells.wide[S.limit] }"
            #expect(try Self.stands(source, "Cells.wide[S.limit]", "{ 9 }", "{ 8 }"))
            #expect(try !Self.stands(source, "Cells.wide[S.limit]", "{ 3 }", "{ 2 }"))
            let literal =
                "\(Self.cells)public struct Slot: ExpressibleByIntegerLiteral { let raw: Int; public init(integerLiteral value: Int) { raw = value } }\npublic func at<N: BinaryInteger>(_ n: N) -> Int { Cells.wide[Int(n % 9)] }"
            #expect(try Self.stands(literal, "Cells.wide[Int(n % 9)]", "raw = value", "raw = value &+ 1"))
        }

        static func targets(_ low: Swift.String, _ others: [Swift.String: Swift.String], reasons: [Fleet.Reason] = []) throws -> Fleet.Trap.Listing {
            let sources = [("low", low, "")] + others.sorted { $0.key < $1.key }.map { ($0.key, $0.value, low) }
            let modules = try sources.map { name, source, lower in
                let files = try Self.module(source, over: lower, named: name).files
                return Fleet.Trap.Module(
                    name: name,
                    package: "t",
                    own: true,
                    files: files.map { (path: name == "low" ? "low.swift" : name == "user" ? "user.swift" : "beside.swift", tree: $0.tree, text: $0.text) }
                )
            }
            return Fleet.Trap.Listing.of(modules, reasons: ["t": reasons])
        }

        @Test func `a reason stays when a target its own neither uses nor is called from changes, and ends when one it uses or a caller does`() throws {
            let low = "public protocol Row { var limit: Int { get } }\npublic struct Cells { public init() {}; public var most: Int { 3 } }"
            let place = "all[Cells().most &+ row.limit]"
            let user = "import low\npackage func at(_ all: [Int], _ row: some Row) -> Int { \(place) }"
            let beside = "import low\npublic struct Loud: Row { public init() {}; public var limit: Int { 7 } }"
            let listing = try Self.targets(low, ["user": user, "beside": beside])
            let reasons = try Self.agreed(try #require((listing.places + listing.undecided).first { $0.code == place }?.place), .safe)
            func stands(_ low: Swift.String, _ user: Swift.String, _ beside: Swift.String) throws -> Swift.Bool {
                try Self.targets(low, ["user": user, "beside": beside], reasons: reasons).harmless.map(\.code) == [place]
            }
            #expect(try stands(low, user, beside))
            #expect(try stands(low, user, beside.replacing("{ 7 }", with: "{ 8 }")))
            #expect(try !stands(low.replacing("{ 3 }", with: "{ 4 }"), user, beside))
            #expect(try !stands(low, user + "\npublic func f(_ all: [Int], _ row: some Row) -> Int { at(all, row) }", beside))
        }

        @Test func `a reason that takes its place off the list is never called ended, also where the reasons of a loop hold each other up`() throws {
            let source = """
                public protocol Row { func at(_ i: Int) -> Int }
                public protocol Hop { func go(_ i: Int) -> Int }
                public struct Cells<Next: Hop>: Row { let a: [Int]; let next: Next; public func at(_ i: Int) -> Int { a[i] &+ next.go(i &+ 1) } }
                public struct Over<Base: Row>: Hop { let base: Base; public func go(_ i: Int) -> Int { base.at(i &+ 2) } }
                """
            let codes = ["next.go(i &+ 1)", "base.at(i &+ 2)"]
            let reasons = try codes.flatMap { try Self.safe(source, $0) }
            let listing = try Self.own(source, reasons: reasons)
            #expect(Swift.Set(listing.harmless.map(\.code)) == Swift.Set(codes))
            #expect(listing.faults.isEmpty)
        }

        static func own(_ source: Swift.String, reasons: [Fleet.Reason] = []) throws -> Fleet.Trap.Listing {
            try Fleet.Trap.Listing.of([module(source)], reasons: ["t": reasons])
        }

        static func safe(_ source: Swift.String, _ code: Swift.String) throws -> [Fleet.Reason] {
            let listing = try Self.own(source)
            return try Self.agreed(try #require((listing.places + listing.undecided + listing.stated).sorted { $0.line < $1.line }.first { $0.code == code }?.place), .safe)
        }

        static let table = """
            public struct Slot { public let raw: Int; public init(clamped i: Int) { raw = i < 0 ? 0 : i > 3 ? 3 : i } }
            public struct Wild { public let raw: Int; public init(_ i: Int) { raw = i } }
            public struct Table { let cells: [Int] = [1, 2, 3, 4]; public init() {}
              public subscript(_ slot: Slot) -> Int { cells[slot.raw] }
              public subscript(_ slot: Wild) -> Int { cells[slot.raw] } }
            """

        @Test func `a reason for one subscript does not answer for another with the same body`() throws {
            let listing = try Self.own(Self.table)
            let places = (listing.places + listing.undecided).filter { $0.code == "cells[slot.raw]" }.sorted { $0.line < $1.line }
            #expect(places.map(\.line) == [4, 5])
            let reasons = try Self.agreed(try #require(places.first?.place), .safe)
            let judged = try Self.own(Self.table, reasons: reasons)
            #expect(judged.harmless.map(\.line) == [4])
            #expect((judged.places + judged.undecided).map(\.line).contains(5))
            let low = try Self.module(Self.table, named: "low")
            let user = "import low\npublic func f(_ i: Int) -> Int { Table()[Wild(i)] }\npublic func g(_ i: Int) -> Int { Table()[Slot(clamped: i)] }"
            let above = Fleet.Trap.Listing.of([.init(name: "low", package: "low", own: false, files: low.files), try Self.module(user, over: Self.table)], reasons: ["low": reasons])
            #expect(above.all.map(\.code) == ["Table()[Wild(i)]"])
        }

        @Test func `a reason ends when the type of a parameter changes`() throws {
            let source = Self.table.split(separator: "\n").filter { !$0.contains("Wild) ->") }.joined(separator: "\n") + "\n}"
            let reasons = try Self.safe(source, "cells[slot.raw]")
            #expect(try Self.own(source, reasons: reasons).harmless.map(\.code) == ["cells[slot.raw]"])
            #expect(try Self.own(source.replacing("_ slot: Slot", with: "_ slot: Wild"), reasons: reasons).harmless.isEmpty)
        }

        @Test func `a reason for a function in one extension does not answer for the same text in another`() throws {
            let source = """
                public struct Box<T> { public let all: [Int]; public init(_ all: [Int]) { self.all = all } }
                extension Box where T == Int { public func first() -> Int { all[0] } }
                extension Box where T == Bool { public func first() -> Int { all[0] } }
                """
            let reasons = try Self.safe(source, "all[0]")
            #expect(try Self.own(source, reasons: reasons).harmless.map(\.line) == [2])
        }

        static let bytes = """
            public struct Scanner {
                let source: [UInt8]
                public init(_ source: [UInt8]) { self.source = source }
                package func contains(_ position: UInt) -> Bool {
                    guard let index = Int(exactly: position) else { return false }
                    return index < source.count
                }
                package func byte(at position: UInt) -> UInt8 {
                    guard let index = Int(exactly: position), index < source.count else { preconditionFailure() }
                    return source[index]
                }
                public func peek(_ position: UInt) -> UInt8? { contains(position) ? byte(at: position) : nil }
                public func size() -> Int { source.count }
            }
            """

        @Test func `a reason in a function that is not public ends when a caller is added or changes`() throws {
            let reasons = try Self.safe(Self.bytes, "preconditionFailure()")
            func harmless(_ source: Swift.String) throws -> [Swift.String] { try Self.own(source, reasons: reasons).harmless.map(\.code) }
            #expect(try harmless(Self.bytes) == ["preconditionFailure()"])
            let raw = Self.bytes + "\nextension Scanner {\n    public func raw(at position: UInt) -> UInt8 { byte(at: position) }\n}"
            let listing = try Self.own(raw, reasons: reasons)
            #expect(listing.harmless.isEmpty)
            #expect((listing.places + listing.undecided).map(\.code).contains("byte(at: position)"))
            #expect(try harmless(Self.bytes.replacing("contains(position) ? byte(at: position) : nil", with: "byte(at: position)")) == [])
            #expect(try harmless(Self.bytes.replacing("return index < source.count", with: "return index <= source.count")) == [])
            #expect(try harmless(Self.bytes.replacing("{ source.count }", with: "{ source.count &+ 1 }")) == ["preconditionFailure()"])
        }

        @Test func `a reason in a function that is not public ends when a caller of its caller changes`() throws {
            let source = "func low(_ a: [Int]) -> Int { a[0] }\nfunc middle(_ a: [Int]) -> Int { low(a) }\npublic func f(_ a: [Int], _ b: Bool) -> Int { b ? middle(a) : 0 }"
            let reasons = try Self.safe(source, "a[0]")
            #expect(try Self.own(source, reasons: reasons).harmless.map(\.code) == ["a[0]"])
            #expect(try Self.own(source.replacing("b ? middle(a) : 0", with: "middle(a)"), reasons: reasons).harmless.isEmpty)
        }

        @Test func `a public function of a type that is not public has callers that count`() throws {
            let source = "struct Low { public func first(_ a: [Int]) -> Int { a[0] } }\npublic func f(_ a: [Int]) -> Int { a.count > 0 ? Low().first(a) : 0 }"
            let reasons = try Self.safe(source, "a[0]")
            #expect(try Self.own(source, reasons: reasons).harmless.map(\.code) == ["a[0]"])
            #expect(try Self.own(source.replacing("a.count > 0 ? Low().first(a) : 0", with: "Low().first(a)"), reasons: reasons).harmless.isEmpty)
        }

        static let classes = """
            public enum Classes {
                static let entries: [UInt8] = {
                    var table = [UInt8](repeating: 0, count: 128)
                    table[0x20] = 1
                    return table
                }()
                static func look(_ byte: UInt8) -> UInt8 { byte < 128 ? entries[Int(byte)] : 0 }
                public static func isSpace(_ byte: UInt8) -> Bool { look(byte) != 0 }
            }
            """

        @Test func `a reason ends when a stored value the place reads changes, here and in the package above`() throws {
            let reasons = try Self.safe(Self.classes, "entries[Int(byte)]")
            func above(_ low: Swift.String) throws -> [Swift.String] {
                try Self.stacked(low, "public func f(_ b: UInt8) -> Bool { Classes.isSpace(b) }", reasons: ["low": reasons]).all.map(\.code)
            }
            let shorter = Self.classes.replacing("count: 128", with: "count: 100")
            #expect(try Self.own(Self.classes, reasons: reasons).harmless.map(\.code) == ["entries[Int(byte)]"])
            #expect(try above(Self.classes) == [])
            #expect(try Self.own(shorter, reasons: reasons).harmless.isEmpty)
            #expect(try above(shorter) == ["Classes.isSpace(b)"])
        }

        @Test func `a reason ends when an initializer that keeps a bound changes, and stays when one of another type does`() throws {
            let reasons = try Self.safe(Self.table, "cells[slot.raw]")
            func lines(_ source: Swift.String) throws -> [Swift.Int] { try Self.own(source, reasons: reasons).harmless.map(\.line) }
            #expect(try lines(Self.table) == [4])
            #expect(try lines(Self.table.replacing("i > 3 ? 3 : i", with: "i > 4 ? 4 : i")) == [])
            #expect(try lines(Self.table.replacing("raw = i }", with: "raw = i &+ 1 }")) == [4])
            #expect(try lines(Self.table + "\nfunc make(_ i: Int) -> Table { Table() }") == [4])
        }

        @Test func `a reason rests on a setter and on its callers, whether or not it tests its value`() throws {
            func source(_ set: Swift.String, _ move: Swift.String) -> Swift.String {
                """
                public struct Scanner {
                    let all: [Int]
                    private var offset = 0
                    public init(_ all: [Int]) { self.all = all }
                    private mutating func set(_ value: Int) { \(set) }
                    public mutating func move(_ by: Int) { \(move) }
                    public func now() -> Int? { all.isEmpty ? nil : all[offset] }
                }
                """
            }
            let moves = ["set(by & 7)", "set(by & 3)"]
            func stands(_ set: Swift.String) throws -> Swift.Bool {
                let reasons = try Self.safe(source(set, moves[0]), "all[offset]")
                #expect(try Self.own(source(set, moves[0]), reasons: reasons).harmless.map(\.code) == ["all[offset]"])
                #expect(try Self.own(source("\(set); _ = 1", moves[0]), reasons: reasons).harmless.isEmpty)
                return try !Self.own(source(set, moves[1]), reasons: reasons).harmless.isEmpty
            }
            #expect(try !stands("precondition(value >= 0); offset = value"))
            #expect(try !stands("offset = value"))
        }

        @Test func `a reason for a call that names only constants rests on no caller and no other value`() throws {
            let source = """
                enum Sizes { static let few = 3 }
                func all() -> [Int] { [1, 2, 3, 4].reversed() }
                func low(_ n: Int) -> Int { precondition(all().count > n); return n }
                func middle(_ n: Int) -> Int { low(Sizes.few) &+ n }
                public func f(_ n: Int) -> Int { middle(n) }
                """
            let reasons = try Self.safe(source, "low(Sizes.few)")
            func stands(_ source: Swift.String) throws -> Swift.Bool { try Self.own(source, reasons: reasons).harmless.count == 1 }
            #expect(try stands(source))
            #expect(try stands(source.replacing("{ middle(n) }", with: "{ middle(n &+ 1) }")))
            #expect(try !stands(source.replacing("few = 3", with: "few = 4")))
        }

        static func stands(_ source: Swift.String, _ code: Swift.String, _ old: Swift.String, _ new: Swift.String) throws -> Swift.Bool {
            let reasons = try Self.safe(source, code)
            #expect(try Self.own(source, reasons: reasons).harmless.map(\.code) == [code])
            #expect(source.contains(old))
            return try !Self.own(source.replacing(old, with: new), reasons: reasons).harmless.isEmpty
        }

        static let cells = "public enum Cells { static let cells: [Int] = [1, 2, 3, 4]; static let wide = [Int](repeating: 1, count: 256) }\n"

        @Test func `a reason ends when a typealias changes, inside the type too`() throws {
            let use = "public func at(_ key: Key) -> Int { Cells.wide[Int(key)] }"
            #expect(try !Self.stands("\(Self.cells)public typealias Key = UInt8\n\(use)", "Cells.wide[Int(key)]", "Key = UInt8", "Key = UInt16"))
            let inside = "\(Self.cells)public struct Box {}\nextension Box { public typealias Key = UInt8 }\nextension Box { \(use) }"
            #expect(try !Self.stands(inside, "Cells.wide[Int(key)]", "Key = UInt8", "Key = UInt16"))
        }

        @Test func `a reason ends when an enum gets a case, and stays when an enum it does not name does`() throws {
            let source =
                "\(Self.cells)public enum Suit: Int { case a, b, c, d }\npublic enum Other: Int { case x }\npublic func at(_ suit: Suit) -> Int { Cells.cells[suit.rawValue] }"
            #expect(try !Self.stands(source, "Cells.cells[suit.rawValue]", "c, d", "c, d, e"))
            #expect(try Self.stands(source, "Cells.cells[suit.rawValue]", "case x", "case x, y"))
        }

        @Test(arguments: [("Slot {", "Slot: Codable {"), ("// more", "extension Slot: Codable {}")])
        func `a reason ends when the type that keeps the bound gets an initializer from a conformance`(_ edit: (Swift.String, Swift.String)) throws {
            let source =
                "\(Self.cells)public struct Slot { public let raw: Int; public init(clamped i: Int) { raw = i < 0 ? 0 : i > 3 ? 3 : i } }\n// more\npublic func at(_ slot: Slot) -> Int { Cells.cells[slot.raw] }"
            #expect(try !Self.stands(source, "Cells.cells[slot.raw]", edit.0, edit.1))
        }

        @Test func `a reason ends when another type conforms to the protocol of a generic place`() throws {
            let source = "\(Self.cells)public protocol Few: FixedWidthInteger {}\nextension UInt8: Few {}\n// more\nfunc at<K: Few>(_ key: K) -> Int { Cells.wide[Int(key)] }"
            #expect(try !Self.stands(source, "Cells.wide[Int(key)]", "// more", "extension UInt16: Few {}"))
            #expect(try Self.stands(source, "Cells.wide[Int(key)]", "// more", "extension UInt16 { func other() {} }"))
        }

        @Test func `a reason ends when a value read through a protocol requirement changes`() throws {
            let source =
                "\(Self.cells)public protocol Sized { static var limit: Int { get } }\npublic struct Small: Sized { public static var limit: Int { 3 } }\nfunc at<S: Sized>(_ s: S.Type) -> Int { Cells.cells[S.limit] }\npublic func f() -> Int { at(Small.self) }"
            #expect(try !Self.stands(source, "Cells.cells[S.limit]", "{ 3 }", "{ 4 }"))
        }

        @Test func `a reason ends when a value a subclass overrides changes, also two classes below`() throws {
            let source =
                "\(Self.cells)class Low { var limit: Int { 1 } }\nclass High: Low { override var limit: Int { 2 } }\nfinal class Top: High { override var limit: Int { 3 } }\nfunc at(_ low: Low) -> Int { Cells.cells[low.limit] }\npublic func f() -> Int { at(Top()) }"
            #expect(try !Self.stands(source, "Cells.cells[low.limit]", "{ 2 }", "{ 4 }"))
            #expect(try !Self.stands(source, "Cells.cells[low.limit]", "{ 3 }", "{ 4 }"))
        }

        @Test func `a reason ends when a bound that only the standard library reads changes`() throws {
            let source = """
                public struct Bytes: RandomAccessCollection {
                    let all: [Int]
                    public var startIndex: Int { 0 }
                    public var endIndex: Int { all.count }
                    public var other: Int { 7 }
                    public subscript(_ position: Int) -> Int { all[position] }
                }
                """
            #expect(try !Self.stands(source, "all[position]", "{ 0 }", "{ Int.min }"))
            #expect(try Self.stands(source, "all[position]", "{ 7 }", "{ 8 }"))
        }

        @Test func `a reason ends when the function that gives a loop its elements changes, in the caller too`() throws {
            let pick = "\(Self.cells)func pick() -> [Int] { [0, 3] }\n"
            let inside = "\(pick)public func sum() -> Int { var sum = 0; for i in pick() { sum &+= Cells.cells[i] }; return sum }"
            #expect(try !Self.stands(inside, "Cells.cells[i]", "[0, 3]", "[0, 4]"))
            let caller = "\(pick)func at(_ i: Int) -> Int { Cells.cells[i] }\npublic func sum() -> Int { var sum = 0; for i in pick() { sum &+= at(i) }; return sum }"
            #expect(try !Self.stands(caller, "Cells.cells[i]", "[0, 3]", "[0, 4]"))
        }

        @Test func `a reason ends when a value it reads is written through a key path`() throws {
            let source =
                "\(Self.cells)public struct Slot { public private(set) var raw: Int; public init(clamped i: Int) { raw = i < 0 ? 0 : i > 3 ? 3 : i }\n// more\n}\npublic func at(_ slot: Slot) -> Int { Cells.cells[slot.raw] }"
            let bump = "public mutating func bump() { let path = \\Slot.raw as WritableKeyPath<Slot, Int>; self[keyPath: path] = 9 }"
            #expect(try !Self.stands(source, "Cells.cells[slot.raw]", "// more", bump))
        }

        @Test func `a reason ends when a key path kept in a constant gets a new user`() throws {
            let source =
                "\(Self.cells)public struct Slot { public private(set) var raw = 0; public init() {}\nstatic let path = \\Slot.raw as WritableKeyPath<Slot, Int> }\n// more\npublic func at(_ slot: Slot) -> Int { Cells.cells[slot.raw] }"
            #expect(try !Self.stands(source, "Cells.cells[slot.raw]", "// more", "public func set(_ slot: inout Slot) { slot[keyPath: Slot.path] = 9 }"))
        }

        @Test func `a reason ends when a function or a constant several steps below changes`() throws {
            let source =
                "\(Self.cells)enum Sizes { static let few = 3 }\nfunc low() -> Int { Sizes.few }\nfunc mid() -> Int { low() }\npublic func f() -> Int { let i = mid(); return Cells.cells[i] }\npublic func g() -> Int { 1 }"
            #expect(try !Self.stands(source, "Cells.cells[i]", "few = 3", "few = 4"))
            #expect(try !Self.stands(source, "Cells.cells[i]", "{ Sizes.few }", "{ Sizes.few &+ 1 }"))
            #expect(try Self.stands(source, "Cells.cells[i]", "{ 1 }", "{ 2 }"))
        }

        @Test func `a reason ends when a step that writes the value it reads gets a caller that does not test`() throws {
            let source = """
                public struct Scanner {
                    let all: [Int]
                    private var offset = 0
                    public init(_ all: [Int]) { self.all = all }
                    private mutating func step() { offset &+= 1 }
                    public mutating func next() { if offset < all.count &- 1 { step() } }
                    // more
                    public func now() -> Int? { all.isEmpty ? nil : all[offset] }
                }
                """
            #expect(try !Self.stands(source, "all[offset]", "// more", "public mutating func skip() { step() }"))
        }

        @Test func `a reason for a call that names only constants ends when what the function called rests on changes`() throws {
            let source =
                "enum Sizes { static let few = 3 }\nfunc all() -> [Int] { [1, 2, 3, 4].reversed() }\nfunc low(_ n: Int) -> Int { precondition(all().count > n); return n }\npublic func f() -> Int { low(Sizes.few) }"
            #expect(try !Self.stands(source, "low(Sizes.few)", "[1, 2, 3, 4]", "[1, 2, 3]"))
        }

        @Test func `a reason ends when a property wrapper gives another value`() throws {
            let source =
                "\(Self.cells)@propertyWrapper public struct Capped { var kept = 0; public init() {}; public var wrappedValue: Int { get { Swift.min(Swift.max(kept, 0), 3) } set { kept = newValue } } }\npublic struct Box { @Capped public var raw: Int; public init() {} }\npublic func at(_ box: Box) -> Int { Cells.cells[box.raw] }"
            #expect(try !Self.stands(source, "Cells.cells[box.raw]", "0), 3)", "0), 4)"))
        }

        @Test func `a reason ends when a literal makes the type that keeps the bound`() throws {
            let source =
                "\(Self.cells)struct Slot: ExpressibleByIntegerLiteral { let raw: Int; init(integerLiteral value: Int) { raw = value } }\nfunc at(_ slot: Slot) -> Int { Cells.cells[slot.raw] }\nlet slot: Slot = 3\npublic func f() -> Int { at(slot) }"
            #expect(try !Self.stands(source, "Cells.cells[slot.raw]", "Slot = 3", "Slot = 4"))
        }

        @Test func `a library call that takes every value is no place, and one beside it that does not stays`() throws {
            let source = """
                import Foundation
                final class Box {}
                public enum Local { @TaskLocal static var depth = 0 }
                public func f(_ calendar: Calendar, _ moment: Date, _ later: Date, _ parts: DateComponents, _ result: Result<Int, any Error>) throws {
                    _ = calendar.isDateInWeekend(moment)
                    _ = calendar.startOfDay(for: moment)
                    _ = calendar.isDate(moment, inSameDayAs: later)
                    _ = calendar.component(.day, from: moment)
                    _ = calendar.dateInterval(of: .month, for: moment)
                    _ = moment < later
                    _ = parts.value(for: .day)
                    _ = Unmanaged.passUnretained(Box()).toOpaque()
                    _ = try result.get()
                    Local.$depth.withValue(1) { withExtendedLifetime(moment) {} }
                    var hasher = Hasher()
                    hasher.combine(1)
                    _ = hasher.finalize()
                    _ = calendar.date(from: parts)
                    _ = calendar.nextDate(after: moment, matching: parts, matchingPolicy: .nextTime)
                }
                """
            #expect(
                try Self.places(source) == [
                    "unseen calendar.date(from: parts)", "unseen calendar.nextDate(after: moment, matching: parts, matchingPolicy: .nextTime)",
                ]
            )
        }

        @Test func `a call of the library that takes every value is no place, and one that asks something of its value is`() throws {
            let source = """
                final class Box {}
                public struct Wide { var pair = (0, 0) }
                public func f<T: FloatingPoint>(_ a: [Int], _ b: [Int], _ r: Range<Int>, _ x: Double, _ t: T, _ path: [any CodingKey]) throws -> Bool {
                    var wide = Wide()
                    _ = withUnsafePointer(to: wide) { UnsafeRawPointer($0) }
                    _ = withUnsafeMutablePointer(to: &wide) { UnsafeMutableRawPointer($0) }
                    var box = Box()
                    _ = isKnownUniquelyReferenced(&box)
                    _ = exchange(&wide, with: Wide())
                    _ = sequence(first: 1.0) { $0 + $0 }
                    _ = r.clamped(to: a.indices)
                    var flag = a.isTriviallyIdentical(to: b)
                    flag.toggle()
                    _ = (abs(x), abs(t))
                    _ = AsyncStream.makeStream(of: Int.self, bufferingPolicy: .bufferingNewest(1))
                    _ = AsyncStream<Never> { _ in }
                    _ = "a.b".replacing(".", with: "")
                    if flag { throw DecodingError.dataCorrupted(.init(codingPath: path, debugDescription: "")) }
                    throw EncodingError.invalidValue(x, .init(codingPath: path, debugDescription: ""))
                }
                public func g(_ x: Int, _ p: UnsafeMutableRawPointer, _ b: AnyObject) {
                    _ = abs(x)
                    _ = "a.b".replacing(".", with: "", maxReplacements: x)
                    _ = p.bindMemory(to: Int.self, capacity: x)
                    _ = unsafeDowncast(b, to: Box.self)
                }
                """
            #expect(
                try Self.places(source) == [
                    "arithmetic abs(x)", "precondition \"a.b\".replacing(\".\", with: \"\", maxReplacements: x)", "unseen p.bindMemory(to: Int.self, capacity: x)",
                    "unseen unsafeDowncast(b, to: Box.self)",
                ]
            )
        }

        @Test func `a keyed container, a lent text and a boxed number take every value, and a capacity or a setting does not`() throws {
            let source = """
                import Foundation
                enum Key: String, CodingKey { case a }
                public struct Kept: Codable {
                    var a: Int?
                    public init(from decoder: any Decoder) throws {
                        let container = try decoder.container(keyedBy: Key.self)
                        a = try container.decodeIfPresent(Int.self, forKey: .a)
                    }
                    public func encode(to encoder: any Encoder) throws {
                        var container = encoder.container(keyedBy: Key.self)
                        try container.encodeIfPresent(a, forKey: .a)
                    }
                }
                public func f(_ text: String, _ fixed: StaticString, _ x: Double, _ n: Int, _ kept: UserDefaults) {
                    text.withCString { _ in }
                    text[...].withCString { _ in }
                    fixed.withUTF8Buffer { _ in }
                    _ = x.truncatingRemainder(dividingBy: 0)
                    _ = (JSONEncoder(), JSONDecoder(), kept.object(forKey: text))
                    _ = (NSNumber(value: n), NSNumber(value: x), NSNumber(value: true), NSNull(), NSMutableArray(), NSMutableDictionary())
                    _ = NSMutableArray(capacity: n)
                    kept.set(text, forKey: text)
                }
                """
            let places = try Self.places(source)
            #expect(places == ["unseen NSMutableArray(capacity: n)", "unseen kept.set(text, forKey: text)"])
        }

        #if os(Linux)
            @Test func `a function of the system that takes only numbers is no place, and one that takes memory or ends a process is`() throws {
                let source = """
                    import Glibc
                    public func f(_ fd: Int32, _ n: Int, _ p: UnsafeMutableRawPointer) {
                        _ = (getpid(), close(fd), dup2(fd, fd), lseek(fd, n, fd), fsync(fd), ftruncate(fd, n), sysconf(fd), listen(fd, fd))
                        _ = (shutdown(fd, fd), sched_yield(), fcntl(fd, fd), fcntl(fd, fd, fd))
                        _ = fcntl(fd, fd, p)
                        _ = read(fd, p, n)
                        _ = kill(fd, fd)
                        _ = setuid(1)
                    }
                    """
                #expect(try Self.places(source) == ["unseen fcntl(fd, fd, p)", "unseen read(fd, p, n)", "unseen kill(fd, fd)", "unseen setuid(1)"])
            }
        #endif

        @Test func `what the closure of such a call does is still a place`() throws {
            let source = "public func f(_ a: [Int], _ i: Int) -> Int { withUnsafePointer(to: a) { $0.pointee[i] } }"
            #expect(try Self.places(source) == ["index $0.pointee[i]"])
        }

        @Test func `a tested count of elements can be removed or appended, and an untested, a negative or an old one cannot`() throws {
            let source = """
                extension Array {
                    public mutating func a(_ k: Int) { guard k >= 0, k <= count else { return }; removeLast(k) }
                    public mutating func b(_ k: UInt) { guard let n = Int(exactly: k), n <= count else { return }; removeFirst(n) }
                    public mutating func c(_ k: Int) { guard k <= count else { return }; removeLast(k) }
                    public mutating func d(_ k: Int) { guard k >= 0, k <= count + 1 else { return }; removeLast(k) }
                    public mutating func e(_ k: Int) { guard k >= 0, k <= count else { return }; removeAll(); removeLast(k) }
                    public mutating func f(_ k: Int, _ o: [Int]) { guard k >= 0, k <= o.count else { return }; removeFirst(k) }
                }
                extension RangeReplaceableCollection {
                    public mutating func g(_ k: UInt) { guard let n = Int(exactly: k), n <= count else { return }; self.removeFirst(n) }
                    public mutating func h(_ k: Int) { guard k >= 0, k <= count else { return }; self.removeAll(); self.removeFirst(k) }
                }
                extension OutputSpan {
                    public mutating func i(_ x: Element, _ k: UInt) { guard let n = Int(exactly: k), n <= freeCapacity else { return }; append(repeating: x, count: n) }
                    public mutating func j(_ x: Element, _ k: UInt) { guard let n = Int(exactly: k), n <= capacity else { return }; append(repeating: x, count: n) }
                }
                """
            #expect(
                try Self.places(source).filter { !$0.hasPrefix("arithmetic") } == [
                    "precondition removeLast(k)", "precondition removeLast(k)", "precondition removeLast(k)", "precondition removeFirst(k)",
                    "index self.removeFirst(k)", "precondition append(repeating: x, count: n)",
                ]
            )
        }

        @Test func `a C function whose one line hands numbers on to a math builtin takes every value, and any other does not`() {
            let header = """
                #define S static inline
                S double a_exp(double x) { return __builtin_exp(x); }
                S float a_atan2f(float y, float x) { return __builtin_atan2f(y, x); }
                S long double a_logl(long double x) { return __builtin_logl(x); }
                S double a_swap(double y, double x) { return __builtin_atan2(x, y); }
                S double a_trap(double x) { __builtin_trap(); return __builtin_exp(x); }
                S double a_read(double *x) { return __builtin_exp(*x); }
                S int a_abs(int x) { return __builtin_abs(x); }
                S double a_bare(double x);
                S double a_twice(double x) { return __builtin_exp(x); }
                S double a_twice(double x) { return other(x); }
                """
            #expect(Fleet.Trap.Shim.total(in: [("a.h", header)]) == ["c:a.h@F@a_exp", "c:a.h@F@a_atan2f", "c:a.h@F@a_logl"])
        }

        @Test func `a C function whose one line hands numbers on to a function of math takes every value, and one of characters does not`() {
            let header = """
                #if defined(_WIN32)
                    # include <math.h>
                #else
                    #include <math.h>
                #endif
                #include <ctype.h>
                static inline double a_acosh(double x) { return acosh(x); }
                static inline float a_powf(float x, float y) { return powf(x, y); }
                static inline long a_lround(double x) { return lround(x); }
                static inline long long a_llrintf(float x) { return llrintf(x); }
                static inline int a_isnan(double x) { return isnan(x); }
                static inline int a_isalpha(int c) { return isalpha(c); }
                static inline int a_letter(double c) { return isalpha(c); }
                static inline double a_nan(const char *tag) { return nan(tag); }
                static inline double a_swap(double x, double y) { return pow(y, x); }
                static inline double a_sum(double x) { return 1 + exp(x); }
                static inline double a_other(double x) { return expo(x); }
                static inline void a_drop(double x) { return exp(x); }
                static inline int a_count(double x) { return __builtin_exp(x); }
                """
            #expect(
                Fleet.Trap.Shim.total(in: [("a.h", header)]) == [
                    "c:a.h@F@a_acosh", "c:a.h@F@a_powf", "c:a.h@F@a_lround", "c:a.h@F@a_llrintf", "c:a.h@F@a_isnan",
                ]
            )
        }

        @Test func `a function of math is known only where its header comes in and no header here gives the name another meaning`() {
            let line = "static inline double a_exp(double x) { return exp(x); }"
            func total(_ headers: Swift.String...) -> Swift.Set<Swift.String> {
                Fleet.Trap.Shim.total(in: headers.enumerated().map { ("\($0.offset).h", $0.element) })
            }
            #expect(total("#include <math.h>\n\(line)") == ["c:0.h@F@a_exp"])
            #expect(total(line).isEmpty)
            #expect(total("#include \"math.h\"\n\(line)").isEmpty)
            #expect(total("#include <math.h>\n\(line)", "double exp(double x);").isEmpty)
            #expect(total("#include <math.h>\n#define exp(x) other(x)\n\(line)").isEmpty)
            #expect(total("#include <math.h>\n#define EXP 1\n\(line)") == ["c:0.h@F@a_exp"])
            #expect(total("#include <math.h>\ndouble b(double x) {\n    return exp(x);\n}\n\(line)") == ["c:0.h@F@a_exp", "c:0.h@F@b"])
            #expect(total("#include <math.h>\nvoid c(double x) {\n    x = exp(x);\n    exp(x);\n}\n\(line)") == ["c:0.h@F@a_exp"])
        }

        @Test func `a count is no place where it cannot be negative, and is one where it can`() throws {
            let split = try Self.split(
                """
                public func f(_ a: [Int], _ span: Span<Int>, _ n: Int, _ m: Int, _ k: Int, _ l: Int, _ small: UInt8) {
                    _ = span.extracting(first: a.count)
                    _ = span.extracting(droppingFirst: Int(small))
                    _ = span.extracting(last: n)
                    _ = repeatElement(1, count: a.count)
                    _ = repeatElement(2, count: m)
                    withUnsafeTemporaryAllocation(of: Int.self, capacity: a.count) { _ in }
                    withUnsafeTemporaryAllocation(of: Int.self, capacity: k) { _ in }
                    many(a.count)
                    if l >= 0 { withUnsafeTemporaryAllocation(of: UInt8.self, capacity: l) { _ in } }
                }
                func many(_ count: Int) { withUnsafeTemporaryAllocation(of: Int.self, capacity: count) { _ in } }
                """
            )
            #expect(
                split.findings == [
                    "precondition span.extracting(last: n)", "precondition repeatElement(2, count: m)",
                    "precondition withUnsafeTemporaryAllocation(of: Int.self, capacity: k) { _ in }",
                ]
            )
            #expect(split.undecided == ["precondition withUnsafeTemporaryAllocation(of: UInt8.self, capacity: l) { _ in }"])
        }

        @Test func `removing at an index found in the collection is no place, and at any other or after a change it is`() throws {
            let places = try Self.places(
                """
                public func f(_ list: [Int], _ other: [Int], _ n: Int) {
                    var a = list
                    if let i = a.firstIndex(of: 1) { a.remove(at: i) }
                    if let j = other.firstIndex(of: 1) { a.remove(at: j) }
                    if n >= 0, n < a.count { a.remove(at: n) }
                    if let k = a.firstIndex(of: 2) {
                        a.removeAll()
                        a.remove(at: k)
                    }
                }
                """
            )
            #expect(places == ["index a.remove(at: j)", "index a.remove(at: k)"])
        }

        @Test func `an index walked from one end of a collection to the other is no place, and one walked past it is`() throws {
            let split = try Self.split(
                """
                public func prefix<C: Collection>(_ c: C, _ holds: (C.Element) -> Bool) -> C.Index {
                    var end = c.startIndex
                    while end != c.endIndex, holds(c[end]) { c.formIndex(after: &end) }
                    return end
                }
                public func suffix<C: BidirectionalCollection>(_ c: C, _ holds: (C.Element) -> Bool) -> C.Index {
                    var start = c.endIndex
                    while start != c.startIndex {
                        let previous = c.index(before: start)
                        guard holds(c[previous]) else { break }
                        start = previous
                    }
                    return start
                }
                public func ends<C: BidirectionalCollection, D: BidirectionalCollection>(_ c: C, _ d: D) -> Bool where C.Element: Equatable, D.Element == C.Element {
                    var own = c.endIndex
                    var other = d.endIndex
                    while other != d.startIndex {
                        guard own != c.startIndex else { return false }
                        c.formIndex(before: &own)
                        d.formIndex(before: &other)
                        guard c[own] == d[other] else { return false }
                    }
                    return true
                }
                public func text(_ string: some StringProtocol) -> Int {
                    let needle = string.utf8
                    var n = needle.startIndex
                    var total = 0
                    while n < needle.endIndex, needle[n] != 0 {
                        total ^= Int(needle[n])
                        n = needle.index(after: n)
                    }
                    return total
                }
                extension Collection {
                    public func hidden(_ pattern: some Collection<Element>, _ same: (Element, Element) -> Bool) -> Bool {
                        var next = pattern.startIndex
                        while next != pattern.endIndex {
                            guard same(pattern[next], pattern[next]) else { return false }
                            pattern.formIndex(after: &next)
                        }
                        return true
                    }
                }
                public func search<C: Collection, D: Collection>(_ c: C, _ d: D) -> Range<C.Index>? where C.Element: Equatable, D.Element == C.Element {
                    var start = c.startIndex
                    while start != c.endIndex {
                        var end = start
                        var next = d.startIndex
                        while next != d.endIndex {
                            guard end != c.endIndex else { return nil }
                            guard c[end] == d[next] else { break }
                            c.formIndex(after: &end)
                            d.formIndex(after: &next)
                        }
                        if next == d.endIndex { return start..<end }
                        c.formIndex(after: &start)
                    }
                    return nil
                }
                """
            )
            #expect(split.findings + split.undecided == [])
        }

        @Test func `an index walked without a test for the end, twice after one test, or from elsewhere stays a place`() throws {
            let places = try Self.places(
                """
                public func free<C: Collection>(_ c: C, _ holds: (C.Element) -> Bool) {
                    var end = c.startIndex
                    while holds(c[end]) { c.formIndex(after: &end) }
                }
                public func twice<C: Collection>(_ c: C) {
                    var place = c.startIndex
                    while place != c.endIndex {
                        c.formIndex(after: &place)
                        c.formIndex(after: &place)
                    }
                }
                public func back<C: BidirectionalCollection>(_ c: C) {
                    var spot = c.endIndex
                    while spot != c.startIndex {
                        spot = c.index(before: spot)
                        spot = c.index(before: spot)
                    }
                }
                public func given<C: BidirectionalCollection>(_ c: C, _ i: C.Index) {
                    var near = i
                    while near != c.startIndex { c.formIndex(before: &near) }
                }
                public func other<C: Collection>(_ c: C, _ d: C) {
                    var step = c.startIndex
                    while step != d.endIndex { d.formIndex(after: &step) }
                }
                public func reset<C: Collection>(_ c: C, _ i: C.Index) {
                    var base = c.startIndex
                    while base != c.endIndex {
                        _ = c[base]
                        base = i
                    }
                }
                """
            )
            #expect(
                places == [
                    "index c[end]", "index c.formIndex(after: &end)", "index c.formIndex(after: &place)", "index c.formIndex(after: &place)",
                    "index c.index(before: spot)", "index c.index(before: spot)", "index c.formIndex(before: &near)", "index d.formIndex(after: &step)",
                    "index c[base]",
                ]
            )
        }

        @Test func `arithmetic of a generic floating-point type is no place, and of any other number is`() throws {
            let places = try Self.places(
                """
                public protocol Real: BinaryFloatingPoint {}
                public struct Ball<Scalar: FloatingPoint> {
                    var r: Scalar
                    public func grown(_ x: Scalar) -> Scalar { var y = 1 - x; y += 2 * r; y.negate(); return -y / 3 }
                    public var twice: Scalar { 2 * r }
                }
                public func real<T: Real>(_ t: T) -> T { [t].map { 1 - $0 }[0] }
                public func number<T: Numeric>(_ t: T) -> T { 1 - t }
                public func signed<T: SignedInteger & FixedWidthInteger, F: FloatingPoint>(_ t: T, _ f: F) -> T { _ = 1 - f; return 2 * t }
                public func whole<F: BinaryFloatingPoint>(_ f: F) -> Int { Int(f) }
                """
            )
            #expect(places == ["index [t].map { 1 - $0 }[0]", "arithmetic 1 - t", "arithmetic 2 * t", "conversion Int(f)"])
        }

        @Test func `a call that can stop only for whole numbers is no place where the caller's number is floating-point`() throws {
            let split = try Self.across(
                """
                public struct Pair<Name, Scalar> {
                    public var a: Scalar
                    public init(_ a: Scalar) { self.a = a }
                }
                extension Pair where Scalar: Numeric {
                    public func dot(_ other: Self) -> Scalar { part(other) + a }
                    func part(_ other: Self) -> Scalar { a * other.a }
                    public static func + (lhs: Self, rhs: Self) -> Self { Self(lhs.a + rhs.a) }
                    public var double: Scalar { a + a }
                    public func at(_ i: Int) -> Scalar { [a + a][i] }
                }
                public func mixed<S: Numeric, T: Numeric>(_ s: S, _ t: T) -> S { _ = t * t; return s * s }
                """,
                """
                public struct Plane<Scalar: FloatingPoint> {
                    public var n: Pair<Int, Scalar>
                    public func f(_ v: Pair<Int, Scalar>) { _ = n.dot(v); _ = n + v; _ = v.double }
                    public func g(_ v: Pair<Int, Scalar>, _ i: Int) { _ = v.at(i) }
                }
                public protocol Grid { associatedtype Component; var pair: Pair<Int, Component> { get } }
                extension Grid where Component: FloatingPoint { public func turn() { _ = pair.dot(pair); _ = 1 - pair.a } }
                extension Grid where Component: Numeric { public func area() { _ = pair.dot(pair) } }
                public func h(_ v: Pair<Int, Double>) { _ = v.dot(v) }
                public func whole<T: Numeric>(_ v: Pair<Int, T>) { _ = v.dot(v) }
                public func count(_ v: Pair<Double, Int>) { _ = v.dot(v) }
                public func both<Scalar: FloatingPoint, T: Numeric>(_ s: () -> Scalar, _ t: () -> T) { _ = mixed(s(), s()); _ = mixed(s(), t()); _ = mixed(t(), s()) }
                """
            )
            #expect((split.findings + split.undecided).sorted() == ["mixed(s(), t())", "mixed(t(), s())", "pair.dot(pair)", "v.at(i)", "v.dot(v)", "v.dot(v)"])
        }

        @Test func `an index of one fixed array lies in another of the same size, and not in one of another size or after a change`() throws {
            let places = try Self.places(
                """
                public struct Vector<let N: Int, Scalar> {
                    var parts: InlineArray<N, Scalar>
                    public func zip(_ other: Self) where Scalar: BitwiseCopyable {
                        for i in parts.indices { _ = other.parts[i] }
                        for i in 0..<N { _ = parts[i] }
                        _ = InlineArray<N, Scalar> { other.parts[$0] }
                    }
                    public func times<let M: Int>(_ a: InlineArray<M, Int>, _ b: InlineArray<M, Int>) -> InlineArray<M, Int> {
                        for i in parts.indices { _ = a[i] }
                        return InlineArray { a[$0] &* b[$0] }
                    }
                }
                public func same<let N: Int, let M: Int>(_ a: InlineArray<N, Int>, _ b: InlineArray<N, Bool>, _ c: InlineArray<M, Int>, _ d: [Int], _ n: Int) {
                    for i in a.indices {
                        _ = b[i]
                        _ = c[i]
                        _ = d[i]
                    }
                    if a.indices.contains(n) { _ = b[n] }
                    for i in a.indices {
                        var j = i
                        j += 1
                        _ = b[j]
                    }
                    for k in -1..<N { _ = a[k] }
                    for m in 0...N { _ = a[m] }
                    let _: InlineArray<M, Int> = .init { a[$0] }
                }
                """
            )
            #expect(places == ["index a[i]", "index c[i]", "index d[i]", "index b[j]", "index a[k]", "index a[m]", "index a[$0]"])
        }

        @Test func `an index of the indices read backwards or in part lies in the array, and not in one of another size or after a change`() throws {
            let places = try Self.places(
                """
                public func back<let N: Int, let M: Int>(_ a: InlineArray<N, Int>, _ b: InlineArray<N, Bool>, _ c: InlineArray<M, Int>, _ d: [Int], _ e: [Int], _ n: Int) {
                    for i in a.indices.reversed() {
                        _ = a[i]
                        _ = b[i]
                        _ = c[i]
                        _ = d[i]
                    }
                    for j in d.indices.reversed() {
                        _ = d[j]
                        _ = e[j]
                    }
                    for k in d.indices.dropFirst(1).reversed() {
                        _ = d[k]
                        _ = d[k + 1]
                    }
                    for l in (0..<d.count).reversed() {
                        _ = d[l]
                        _ = e[l]
                    }
                    for m in (0...d.count).reversed() { _ = d[m] }
                    for o in d.reversed() { _ = d[o] }
                }
                public func shortened(_ d: [Int], _ n: Int) {
                    var f = d
                    for p in f.indices.reversed() {
                        _ = f[p]
                        f.removeLast(n)
                    }
                    var g = d
                    for q in g.indices.reversed() { g[q] = 1 }
                }
                public struct Steps {
                    var rows: [Int]
                    var indices: Range<Int> { 0..<9 }
                    public func walk() { for r in indices.reversed() { _ = rows[r] } }
                }
                """
            )
            #expect(
                places.filter { $0.hasPrefix("index") } == [
                    "index c[i]", "index d[i]", "index e[j]", "index d[k + 1]", "index e[l]", "index d[m]", "index d[o]", "index f[p]", "index rows[r]",
                ]
            )
        }

        @Test func `an index zip or a closure takes from the indices lies in the array, and not in another or after a change`() throws {
            let places = try Self.places(
                """
                public func paired(_ a: [Int], _ b: [Int]) {
                    for (i, x) in zip(a.indices, b) {
                        _ = a[i]
                        _ = b[i]
                        _ = a[x]
                    }
                    for (y, j) in zip(b, a.indices.dropFirst(1)) {
                        _ = a[j]
                        _ = a[y]
                    }
                    var c = a
                    for (k, _) in zip(c.indices, b) {
                        _ = c[k]
                        c.removeAll()
                    }
                }
                public func mapped(_ a: [Int], _ b: [Int]) {
                    _ = a.indices.map { a[$0] }
                    _ = a.indices.map { b[$0] }
                    _ = a.indices.reversed().map { l in a[l] }
                    _ = a.map { a[$0] }
                    var c = a
                    a.indices.forEach { _ in c.removeAll() }
                    c.indices.forEach { m in
                        _ = c[m]
                        c.removeAll()
                    }
                }
                """
            )
            #expect(places.filter { $0.hasPrefix("index") } == ["index b[i]", "index a[x]", "index a[y]", "index c[k]", "index b[$0]", "index a[$0]", "index c[m]"])
        }

        @Test func `an index a loop runs over is a place where the loop changes what bounds it`() throws {
            let places = try Self.places(
                """
                public func f(_ d: [Int], _ m: Int) {
                    var a = d
                    for i in a.indices {
                        _ = a[i]
                        a.removeLast()
                    }
                    var b = d
                    for j in 0..<b.count {
                        _ = b[j]
                        b.removeAll()
                    }
                    var c = d
                    for (k, _) in c.enumerated() {
                        _ = c[k]
                        c.removeAll()
                    }
                }
                """
            )
            #expect(places.filter { $0.hasPrefix("index") } == ["index a[i]", "index b[j]", "index c[k]"])
        }

        @Test func `an index a loop runs over is no place where the loop ends after it changes what bounds it, and is one where it may go on`() throws {
            let places = try Self.places(
                """
                public func ended(_ d: [Int], _ m: Int) {
                    var a = d
                    for i in a.indices where a[i] == m {
                        a.removeAll()
                        break
                    }
                    var b = d
                    for j in 0..<b.count {
                        guard b[j] == m else { continue }
                        b.removeAll()
                        return
                    }
                }
                public func goes(_ d: [Int], _ m: Int) {
                    var a = d
                    for i in a.indices {
                        if a[i] == m {
                            a.removeAll()
                            if m > 3 { continue }
                            break
                        }
                    }
                    var b = d
                    for j in b.indices {
                        inner: if b[j] == m {
                            b.removeAll()
                            break inner
                        }
                    }
                    var c = d
                    for k in c.indices {
                        switch c[k] {
                        case m:
                            c.removeAll()
                            break

                        default: continue
                        }
                    }
                    var e = d
                    for l in e.indices {
                        _ = e[l]
                        for _ in d {
                            e.removeAll()
                            break
                        }
                    }
                }
                """
            )
            #expect(places.filter { $0.hasPrefix("index") } == ["index a[i]", "index b[j]", "index c[k]", "index e[l]"])
        }

        @Test(.bug("https://github.com/rule-codes/fleet/issues/164")) func `an expression nested a hundred calls deep is read`() throws {
            let calls = Swift.String(repeating: "same(", count: 100)
            let closed = Swift.String(repeating: ")", count: 100)
            let source = "func same(_ x: Int) -> Int { x }\npublic func f(_ a: [Int]) -> Int {\n    \(calls)a[0]\(closed)\n}"
            #expect(try Self.places(source) == ["index a[0]"])
        }

        @Test func `code a macro writes is no place at a position of the file, and the argument it was given is`() throws {
            let source = "import Testing\npublic func f(_ a: [Int]) {\n    #expect(a[0] == 1)\n}"
            #expect(try Self.places(source) == ["index a[0]"])
        }
    }
#endif
