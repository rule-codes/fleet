#if Command
    import Fleet
    import Fleet_Reason
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Listing.Carried Tests` {
        typealias Main = `Fleet.Trap Tests`

        static func lists(_ source: Swift.String) throws -> (stated: [Swift.String], open: [Swift.String]) {
            let listing = try Main.own(source)
            return (listing.stated.map(\.code), (listing.places + listing.undecided).sorted { ($0.line, $0.column) < ($1.line, $1.column) }.map(\.code))
        }

        @Test func `a collection states what its protocol asks of a position, and nothing else it traps on`() throws {
            let lists = try Self.lists(
                """
                public struct Few: Collection {
                    var base: [Int]
                    var ready: Bool
                    public var startIndex: Int { 0 }
                    public var endIndex: Int { base.count }
                    public func index(after i: Int) -> Int { precondition(i < endIndex); precondition(ready); return i &+ 1 }
                    public subscript(position: Int) -> Int { base[position] }
                    public subscript(named position: Int) -> Int { base[position] }
                    public func first(at position: Int) -> Int { base[position] }
                }
                """
            )
            #expect(lists.stated == ["precondition(i < endIndex)", "base[position]"])
            #expect(lists.open == ["precondition(ready)", "base[position]", "base[position]"])
        }

        @Test func `a subscript by key is not the subscript a collection asks for, and one by position or by a range is`() throws {
            let lists = try Self.lists(
                """
                public struct Map: Collection {
                    var base: [Int]
                    public var startIndex: Int { 0 }
                    public var endIndex: Int { base.count }
                    public func index(after i: Int) -> Int { i &+ 1 }
                    public subscript(position: Int) -> Int { base[position] }
                    public subscript(bounds: Range<Int>) -> ArraySlice<Int> { base[bounds] }
                    public subscript(key: UInt8) -> Int { base[Int(key)] }
                }
                """
            )
            #expect(lists.stated == ["base[position]", "base[bounds]"])
            #expect(lists.open == ["base[Int(key)]"])
        }

        @Test func `a subscript of a type that is no collection states nothing`() throws {
            let lists = try Self.lists("public struct Few { var base: [Int]; public subscript(position: Int) -> Int { base[position] } }")
            #expect(lists.stated.isEmpty)
            #expect(lists.open == ["base[position]"])
        }

        @Test func `a method that has the name of a parameter hands nothing over`() throws {
            let lists = try Self.lists(
                """
                public struct Part<Base: Collection> {
                    var base: Base
                    var last: Base.Index
                    @unsafe public func moved(by distance: Int) -> Int { base.distance(from: last, to: base.startIndex) }
                    @unsafe public func moved(to distance: Base.Index) -> Int { base.distance(from: last, to: distance) }
                }
                """
            )
            #expect(lists.stated == ["base.distance(from: last, to: distance)"])
            #expect(lists.open == ["base.distance(from: last, to: base.startIndex)"])
        }

        @Test func `a sum states nothing, for its protocol names no condition`() throws {
            let lists = try Self.lists(
                """
                func first(_ a: Int) -> Int { precondition(a > 0); return a }
                public struct Step: AdditiveArithmetic {
                    var a: Int
                    public static var zero: Step { Step(a: 0) }
                    public static func + (l: Step, r: Step) -> Step { Step(a: first(l.a)) }
                    public static func - (l: Step, r: Step) -> Step { l }
                }
                """
            )
            #expect(lists.stated.isEmpty)
            #expect(lists.open == ["precondition(a > 0)", "first(l.a)"])
        }

        static let unsafe = """
            @unsafe public func at(_ a: [Int], _ i: Int) -> Int { a[i] }
            public func through(_ a: [Int], _ i: Int) -> Int { unsafe at(a, i) }
            """

        @Test func `an unsafe function states what it asks of its arguments, and its caller is a place`() throws {
            let lists = try Self.lists(
                """
                \(Self.unsafe)
                @unsafe public func next(_ a: [Int], _ i: Int) -> Int { a[i] + 1 }
                @unsafe public func own(_ a: Int) -> Int { let b: Int? = Int("\\(a)"); return b! }
                """
            )
            #expect(lists.stated == ["a[i]", "a[i]"])
            #expect(lists.open == ["at(a, i)", "a[i] + 1", "b!"])
        }

        @Test func `a reason on the caller of such a function is needed`() throws {
            let place = try #require(try Main.own(Self.unsafe).places.first { $0.code == "at(a, i)" }?.place)
            let listing = try Main.own(Self.unsafe, reasons: Main.agreed(place, .precondition))
            #expect(listing.stated.map(\.code) == ["a[i]", "at(a, i)"])
            #expect(listing.faults.isEmpty)
        }
    }
#endif
